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
            env.pop("SAPD_DIR", None)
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
        self.assertLess(asm.index("APPLEID must be 0 or 1"), asm.index('log "2/4 iOS 16.5 IPSW'))
        self.assertIn("--sapd-only", (ROOT / "tools/appleid/setup.sh").read_text())
        self.assertIn("--bootstrap", (ROOT / "tools/appleid/setup.sh").read_text())

    @staticmethod
    def _fake_cmd(path, body):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("#!/bin/sh\n" + body + "\n")
        os.chmod(path, 0o755)

    def _bootstrap_env(self, td, pkg_config=None, stale_shim=None):
        base = pathlib.Path(td)
        home = base / "home"
        bin_dir = base / "bin"
        theos = base / "theos"
        toolchain = theos / "toolchain/linux/iphone/bin"
        sdk = theos / "sdks/iPhoneOS16.5.sdk"
        opt = base / "opt"
        for d in (home, bin_dir, toolchain, opt, sdk / "System/Library/Frameworks",
                  base / "empty-pc"):
            d.mkdir(parents=True, exist_ok=True)
        ld64 = toolchain / "ld"
        self._fake_cmd(ld64, "exit 0")
        sapd = base / "sapd"
        (sapd / "sap-cache/apple-assets-v2").mkdir(parents=True)
        self._fake_cmd(sapd / "sapd-ios", "exit 0")
        (sapd / "sap-cache/apple-assets-v2/CoreFP").write_text("x")
        for name in ("curl", "tar", "python3", "clang", "clang++", "llvm-ar", "llvm-ranlib",
                     "llvm-install-name-tool", "patch", "git", "make", "g++", "xz", "ldid"):
            self._fake_cmd(bin_dir / name, "exit 0")
        self._fake_cmd(bin_dir / "go", 'if [ "$1" = version ]; then echo "go version go1.27.5 linux/amd64"; fi')
        self._fake_cmd(bin_dir / "cmake", 'if [ "$1" = --version ]; then echo "cmake version 3.31.6"; fi')
        self._fake_cmd(bin_dir / "ninja", 'if [ "$1" = --version ]; then echo "1.12.1"; fi')
        called = base / "apt-called"
        self._fake_cmd(bin_dir / "apt-get",
                       'echo "$@" >> ' + str(called) + '; case "$1" in update) exit 0 ;; esac; exit 1')
        self._fake_cmd(bin_dir / "sudo", 'exec "$@"')
        if stale_shim is not None:
            self._fake_cmd(bin_dir / "pkg-config", stale_shim)
        elif pkg_config is not None:
            self._fake_cmd(bin_dir / "pkg-config", pkg_config)
        env = dict(os.environ, HOME=str(home), LOCAL_BIN=str(bin_dir), LOCAL_OPT=str(opt),
                   THEOS=str(theos), SDK=str(sdk), LD64=str(ld64), SAPD_DIR=str(sapd),
                   XDG_CACHE_HOME=str(base / "cache"), PKG_CONFIG_LIBDIR=str(base / "empty-pc"),
                   PKG_CONFIG_PATH="")
        return env, bin_dir, called

    def test_setup_bootstrap_prereq_packages_and_shim_marker(self):
        setup = (ROOT / "tools/appleid/setup.sh").read_text()
        for needle in ("llvm", "build-essential", "patch", "pkg-config", "libplist-dev",
                       "libssl-dev", "xz-utils", "pkg-config --exists libplist-2.0",
                       "pkg-config --exists libcrypto", "hakios pkg-config shim",
                       "--version) echo 0.29.2", "apt-get install -y"):
            self.assertIn(needle, setup)
        ensure = (ROOT / "tools/appleid/ensure-sapd.sh").read_text()
        for pkg in ("llvm", "build-essential", "patch", "pkg-config",
                    "libplist-dev", "libssl-dev"):
            self.assertIn(pkg, ensure)

    def test_setup_bootstrap_prereqs_present_skips_apt(self):
        script = ROOT / "tools/appleid/setup.sh"
        with tempfile.TemporaryDirectory() as td:
            env, bin_dir, called = self._bootstrap_env(
                td, pkg_config='case "$*" in *libplist-2.0*|*libcrypto*) exit 0 ;; esac; exit 1')
            run = subprocess.run(["bash", str(script), "--sapd-only", "--bootstrap"],
                                 env=env, capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertFalse(called.exists())
            self.assertNotIn("apple-auth", run.stdout)
            self.assertIn("sapd-ios and SAP assets already present", run.stdout)

    def test_setup_bootstrap_apt_installs_missing_pkg_config_libs(self):
        script = ROOT / "tools/appleid/setup.sh"
        with tempfile.TemporaryDirectory() as td:
            env, bin_dir, called = self._bootstrap_env(td, pkg_config="exit 1")
            run = subprocess.run(["bash", str(script), "--sapd-only", "--bootstrap"],
                                 env=env, capture_output=True, text=True)
            self.assertNotEqual(run.returncode, 0)
            log = called.read_text()
            self.assertIn("update -qq", log)
            self.assertIn("install -y -qq", log)
            self.assertIn("libplist-dev", log)
            self.assertIn("libssl-dev", log)
            self.assertIn("sudo apt-get install -y", run.stderr)
            self.assertIn("libplist-dev", run.stderr)

    def test_setup_bootstrap_removes_stale_pkg_config_shim(self):
        script = ROOT / "tools/appleid/setup.sh"
        shims = (
            'case "$1" in\n    --version) echo 0.29.2; exit 0 ;;\nesac\nexit 1',
            '# hakios pkg-config shim\nexit 1',
        )
        for shim in shims:
            with self.subTest(shim=shim.splitlines()[0]):
                with tempfile.TemporaryDirectory() as td:
                    env, bin_dir, called = self._bootstrap_env(td, stale_shim=shim)
                    run = subprocess.run(["bash", str(script), "--sapd-only", "--bootstrap"],
                                         env=env, capture_output=True, text=True)
                    self.assertFalse((bin_dir / "pkg-config").exists())
                    self.assertIn("removing the old pkg-config shim", run.stdout)
                    self.assertNotEqual(run.returncode, 0)
                    log = called.read_text()
                    self.assertIn("libplist-dev", log)
                    self.assertIn("libssl-dev", log)

    def test_license_and_docs_record_gpl_fairplay_and_local_sapd(self):
        lic = (ROOT / "THIRD_PARTY_LICENSES.md").read_text()
        self.assertIn("GPL-3.0-or-later", lic)
        self.assertIn("fpdec", lic)
        self.assertIn("local", lic.lower())
        allow = (ROOT / "tools/provenance.allow").read_text()
        self.assertIn("userland/src/fpdec/", allow)
        readme = (ROOT / "tools/appleid/README.md").read_text()
        self.assertIn("ensure-sapd.sh", readme)
        self.assertIn("/v1/fairplay/import", readme)
        self.assertIn("/v1/fairplay/forget", readme)

    def test_docs_and_ci_cover_default_appleid_fairplay(self):
        check = (ROOT / ".github/workflows/check.yml").read_text()
        self.assertIn("python3 tools/tests/test-munch-appleid.py", check)
        readme = (ROOT / "tools/appleid/README.md").read_text()
        for needle in ("APPLEID=0", "SAPD_DIR=", "SAPD_DIR=/path",
                       "/redwood/bin/munch_fpdec", "/var/log/munch_fpdec.log",
                       "/v1/fairplay/status", "scan=0", "MUNCH_FAIRPLAY",
                       "af86971ae72ec3ed3d0a699107c4e882324c941b",
                       "libplist-dev", "libssl-dev"):
            self.assertIn(needle, readme)
        kit = (ROOT / "devices/munch/kit/README.md").read_text()
        for needle in ("munch_fpdec", "ensure-sapd.sh", "APPLEID=0",
                       "SAPD_DIR=", "/redwood/bin/munch_fpdec"):
            self.assertIn(needle, kit)
        top = (ROOT / "README.md").read_text()
        self.assertIn("munch_fpdec", top)
        self.assertNotIn("no Apple services", top)
        legal = (ROOT / "docs/legal-review.md").read_text()
        self.assertIn("GPL-3.0-or-later", legal)
        self.assertIn("tiann/iDroid PR #4065", legal)
        log = (ROOT / "CHANGELOG.md").read_text()
        self.assertIn("munch Apple ID", log)


if __name__ == "__main__":
    unittest.main()
