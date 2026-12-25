#!/usr/bin/env python3
"""Static wiring checks for the munch Apple ID by default build."""
import os
import pathlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


class MunchAppleIdTest(unittest.TestCase):
    def test_fpdec_is_vendored_and_built_into_munch_bin(self):
        for name in ("redwood_fpdec.c", "redwood_fpdec.h", "adhoc_sign.h", "LICENSE"):
            path = ROOT / "userland/src/fpdec" / name
            self.assertTrue(path.is_file(), path)
        build = (ROOT / "userland/build.sh").read_text()
        self.assertIn("src/fpdec/redwood_fpdec.c", build)
        self.assertIn("-o obj/munch_fpdec", build)
        self.assertIn("install -m 0755 obj/munch_fpdec root/bin/", build)
        self.assertIn("GPL-3.0-or-later", (ROOT / "userland/src/fpdec/redwood_fpdec.c").read_text())

    def test_fairplay_api_helpers_and_endpoints(self):
        src = (ROOT / "userland/src/munch_anisetted.mm").read_text()
        for needle in ("/v1/fairplay/import", "/v1/fairplay/forget",
                       "run_import_sync", "forget_all_creds"):
            self.assertIn(needle, src)
        self.assertIn('"/redwood/bin/munch_fpdec"', src)
        self.assertIn('"/var/log/munch_fpdec.log"', src)
        self.assertNotIn("redwood_fpdec[auto]", src)
        for line in src.splitlines():
            if re.search(r"logf\(|fprintf\(|snprintf\(", line):
                if ("selector" in line or "req_body" in line):
                    self.fail("secret/body must not be logged: " + line.strip())

    def test_fairplay_api_host_helpers(self):
        source = ROOT / "tools/tests/fairplay_api_test.cpp"
        self.assertTrue(source.is_file(), source)
        with tempfile.TemporaryDirectory(prefix="munch-fairplay-api-") as tmp:
            binary = pathlib.Path(tmp) / "fairplay_api_test"
            build = subprocess.run(
                ["g++", "-std=c++20", "-Wall", "-Wextra", "-Werror",
                 "-I", str(ROOT / "userland/src"), str(source), "-o", str(binary)],
                capture_output=True, text=True)
            self.assertEqual(build.returncode, 0, build.stderr)
            run = subprocess.run([str(binary)], capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)

    def test_compat16_has_fairplay_install_hooks(self):
        src = (ROOT / "userland/src/appleid/munch_compat16.m").read_text()
        for needle in ("validateSinfWithError:", "finalizeInstallationWithError:",
                       "-42056", "-42057", ".rw_fpdec_armed", ".rw_fpdec_req_",
                       "/v1/fairplay/decrypt", "127.0.0.1", "6969",
                       "_dyld_register_func_for_add_image"):
            self.assertIn(needle, src)
        self.assertNotIn("NSURLSession", src)
        build = (ROOT / "userland/build.sh").read_text()
        self.assertIn("libhakios.compat16.dylib AppStore appstored amsaccountsd installd", build)

    def test_munch_appleid_defaults_on_and_prebuilt_needs_no_compiler(self):
        build = (ROOT / "userland/build.sh").read_text()
        # default for munch, explicit opt-out recognized
        self.assertIn("appleid_set=${APPLEID+x}", build)
        self.assertIn("APPLEID=${APPLEID:-0}", build)
        self.assertIn('if is_munch && [ -z "$appleid_set" ]; then APPLEID=1; fi', build)
        self.assertNotIn('[ "${APPLEID:-0}" = 1 ]', build)
        # prebuilt guard around anisetted build/deps
        start = build.index('if [ "$APPLEID" = 1 ]')
        block = build[start:build.index('if [ "${MUNCH_PASSCODE:-0}" = 1 ]', start)]
        self.assertIn('if [ -n "$PREBUILT" ]', block)
        self.assertIn("xnu-clang++", block)
        self.assertIn("obj/munch_anisetted", block)
        self.assertIn("sapd-ios", block)

    def test_kit_build_enables_appleid_but_not_sapd(self):
        kit = (ROOT / "devices/munch/kit/build-kit.sh").read_text()
        self.assertIn("tools/mk-appleid-deps.sh", kit)
        self.assertIn("APPLEID=1", kit)
        self.assertIn("MUNCH_FAIRPLAY=1", kit)
        self.assertLess(kit.index("tools/mk-appleid-deps.sh"), kit.index("bash userland/build.sh"))
        self.assertNotIn("tools/sapd", kit)
        self.assertNotIn("sap-assets", kit)
        mk = (ROOT / "tools/make-kit.sh").read_text()
        for name in ("sapd-ios", "apple-assets-v2", "CoreFP"):
            self.assertIn(name, mk)
        for wf in ("kit.yml", "dev.yml"):
            text = (ROOT / ".github/workflows" / wf).read_text()
            self.assertIn("cmake", text)
            self.assertNotIn("build-ios.sh", text)
            self.assertNotIn("tools/appleid/setup.sh", text)

    def test_ensure_sapd_uses_cache_and_bootstraps_on_miss(self):
        script = ROOT / "tools/appleid/ensure-sapd.sh"
        self.assertTrue(script.is_file())
        self.assertTrue(os.access(script, os.X_OK))
        with tempfile.TemporaryDirectory() as td:
            home = pathlib.Path(td) / "home"
            cache = home / "hakios-build/sapd"
            (cache / "sap-cache/apple-assets-v2").mkdir(parents=True)
            (cache / "sapd-ios").write_text("#!/bin/sh\n"); os.chmod(cache / "sapd-ios", 0o755)
            (cache / "sap-cache/apple-assets-v2/CoreFP").write_text("x")
            called = pathlib.Path(td) / "called"
            stub = pathlib.Path(td) / "setup.sh"
            stub.write_text("#!/bin/sh\necho \"$@\" > " + str(called) + "\n")
            os.chmod(stub, 0o755)
            env = dict(os.environ, HOME=str(home), SAPD_SETUP_SCRIPT=str(stub))
            subprocess.run(["bash", str(script)], env=env, check=True)
            self.assertFalse(called.exists())
            (cache / "sap-cache/apple-assets-v2/CoreFP").unlink()
            subprocess.run(["bash", str(script)], env=env, check=True)
            self.assertEqual(called.read_text().strip(), "--sapd-only --bootstrap")

    def test_assemble_enables_appleid_and_calls_ensure_sapd(self):
        asm = (ROOT / "devices/munch/kit/assemble.sh").read_text()
        self.assertIn("ensure-sapd.sh", asm)
        self.assertLess(asm.index("ensure-sapd.sh"), asm.index("PREBUILT=1"))
        self.assertIn("APPLEID", asm)
        self.assertIn("SAPD_DIR", asm)
        self.assertIn("--sapd-only", (ROOT / "tools/appleid/setup.sh").read_text())
        self.assertIn("--bootstrap", (ROOT / "tools/appleid/setup.sh").read_text())


if __name__ == "__main__":
    unittest.main()
