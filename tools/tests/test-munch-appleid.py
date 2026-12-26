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
        # apple-auth/mbedTLS deps are built for prepared worktrees too, not only fresh builds.
        self.assertIn("\nrun appleid-deps bash tools/mk-appleid-deps.sh\n", kit)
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

    @staticmethod
    def _brace_block(text, start):
        open_at = text.index("{", start)
        depth = 0
        for i in range(open_at, len(text)):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    return text[open_at + 1:i]
        raise AssertionError("unbalanced braces")

    @staticmethod
    def _argv_token(raw):
        raw = raw.strip()
        if raw == "NULL":
            return ("null", raw)
        m = re.match(r'^\(char \*\)\s*"((?:[^"\\]|\\.)*)"$', raw)
        if m:
            return ("lit", m.group(1))
        m = re.match(r"^(?:\(char \*\)\s*)?([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*\(\))?)$", raw)
        if m:
            return ("expr", raw)
        raise AssertionError("unexpected argv token: " + raw)

    def test_fpdec_argv_matches_cli_parser(self):
        """munch_anisetted's munch_fpdec arguments must be accepted by the vendored CLI parser."""
        src = (ROOT / "userland/src/munch_anisetted.mm").read_text()
        # The legacy --resign <ldid path> argument and its ldid_bin plumbing are gone.
        self.assertNotIn("ldid_bin", src)
        self.assertNotIn("RW_FPDEC_LDID_DEFAULT", src)
        self.assertNotIn("/var/jb/usr/bin/ldid", src)

        parser = (ROOT / "userland/src/fpdec/redwood_fpdec.c").read_text()
        loop_at = parser.index("for (int i = 1; i < argc; i++) {")
        loop_end = parser.index("int modes =", loop_at)
        parser_flags = set(re.findall(r'strcmp\(argv\[i\], "(--[a-z0-9-]+)"\)', parser[loop_at:loop_end]))
        arity = {
            "--inspect": 1, "--import": 1, "--bundle": 1, "--stamp-teamid": 2,
            "--scan-installed": 0, "--offline-decrypt": 0, "--cred": 1,
            "--cred-dir": 1, "--dir": 1, "--apps-root": 1, "--resign": 0,
            "--no-resign": 0, "--selector": 1, "--dry-run": 0, "--json": 0,
        }
        self.assertEqual(parser_flags, set(arity),
                         "update this argv contract test when the fpdec CLI options change")

        def check_argv(tokens, label):
            self.assertEqual(tokens[0][0], "expr", label)
            self.assertIn("fpdec_bin", tokens[0][1], label)
            i = 1
            while i < len(tokens):
                kind, val = tokens[i]
                self.assertEqual(kind, "lit",
                                 f"{label}: option expected at argv[{i}], got {val!r}")
                self.assertIn(val, parser_flags, f"{label}: fpdec rejects option {val}")
                n = arity[val]
                args = tokens[i + 1:i + 1 + n]
                self.assertEqual(len(args), n, f"{label}: {val} wants {n} argument(s)")
                for ak, av in args:
                    self.assertNotEqual(ak, "null", f"{label}: {val} is missing its argument")
                    self.assertFalse(ak == "lit" and av.startswith("--"),
                                     f"{label}: {val} takes {n} argument(s), got option {av}")
                i += 1 + n
                if i < len(tokens) and tokens[i][0] == "null":
                    self.assertEqual(i, len(tokens) - 1, label)
                    return
            self.fail(f"{label}: argv is not NULL-terminated")

        def fn_body(name):
            m = re.search(r"std::string\s+" + re.escape(name) + r"\s*\([^)]*\)\s*\{", src)
            self.assertIsNotNone(m, name)
            return self._brace_block(src, m.start())

        for fn in ("run_scan_sync", "run_bundle_sync"):
            body = fn_body(fn)
            m = re.search(r"char \*argv_\w+\[\d+\]\s*=\s*\{(.*?)\};", body, re.S)
            self.assertIsNotNone(m, f"{fn}: argv initializer not found")
            raw_tokens = [t.strip() for t in m.group(1).split(",") if t.strip()]
            tokens = [self._argv_token(t) for t in raw_tokens]
            self.assertEqual(tokens[-1][0], "null", fn)
            check_argv(tokens, fn)

        imp = re.findall(r"argv_imp\[ai\+\+\]\s*=\s*([^;]+);", fn_body("run_import_sync"))
        self.assertGreaterEqual(len(imp), 8)
        check_argv([self._argv_token(a) for a in imp], "run_import_sync")

        # The old caller passed a path after --resign; the validator must reject that shape.
        old_argv = [self._argv_token(t) for t in (
            '(char *)fpdec_bin.c_str()', '(char *)"--scan-installed"',
            '(char *)"--apps-root"', '(char *)apps_root.c_str()',
            '(char *)"--cred-dir"', '(char *)cred_dir.c_str()',
            '(char *)"--resign"', '(char *)ldid_bin.c_str()',
            '(char *)"--json"', 'NULL')]
        with self.assertRaises(AssertionError):
            check_argv(old_argv, "old --resign ldid_bin")

    def test_appleid_license_staging_for_source_and_prebuilt(self):
        build = (ROOT / "userland/build.sh").read_text()
        start = build.index('if [ "$APPLEID" = 1 ]')
        block = build[start:build.index('if [ "${MUNCH_PASSCODE:-0}" = 1 ]', start)]
        self.assertIn("mkdir -p root/lib root/sbin root/share/appleid", block)
        self.assertIn("cp src/fpdec/LICENSE root/share/appleid/fpdec-LICENSE", block)
        self.assertIn("cp src/appleid/LICENSE.nabu root/share/appleid/", block)
        for lic, src in (("apple-auth-LICENSE", "$AID/apple-auth/LICENSE"),
                         ("mbedtls-LICENSE", "$AID/mbedtls/LICENSE")):
            self.assertIn(src, block)
            self.assertIn(f'cp "{src}" obj/{lic}', block)
            self.assertIn(f'cp "{src}" root/share/appleid/{lic}', block)
        prebuilt_start = block.index('if [ -n "$PREBUILT" ]')
        prebuilt = block[prebuilt_start:block.index("\telse\n\t\tAID=", prebuilt_start)]
        for lic in ("apple-auth-LICENSE", "mbedtls-LICENSE"):
            self.assertIn(f"../prebuilt/userland/{lic}", prebuilt)
        self.assertIn("root/share/appleid/", prebuilt)

    def test_policy_and_status_docs_match_default_appleid(self):
        legal = (ROOT / "LEGAL.md").read_text()
        self.assertNotIn("not supported and not a goal", legal)
        self.assertNotIn("Signing in to an Apple account is not possible here", legal)
        for needle in ("26 December 2026", "APPLEID=1", "APPLEID=0", "sapd",
                       "GPL-3.0-or-later", "docs/legal-review.md"):
            self.assertIn(needle, legal)
        comparison = (ROOT / "docs/comparison.md").read_text()
        self.assertNotIn("no project here can", comparison)
        for needle in ("Apple ID", "APPLEID=1", "APPLEID=0", "validation pending"):
            self.assertIn(needle, comparison)
        index = (ROOT / "docs/index.md").read_text()
        self.assertNotIn("not supported and not a goal", index)
        for needle in ("26 December 2026", "APPLEID=1", "APPLEID=0", "legal-review.md"):
            self.assertIn(needle, index)
        dev = (ROOT / "devices/munch/README.md").read_text()
        self.assertNotIn("Passcode, Apple ID, Face ID", dev)
        for needle in ("Passcode, Face ID", "Apple ID, iCloud, App Store", "APPLEID=1",
                       "validation pending", "Secure Enclave"):
            self.assertIn(needle, dev)
        readme = (ROOT / "README.md").read_text()
        self.assertNotIn("App Store sign-in work", readme)
        self.assertIn("enabled (default `APPLEID=1`); kit/device validation pending", readme)
        for needle in ("Face ID and the Secure Enclave are still absent",
                       "kit/device validation pending"):
            self.assertIn(needle, readme)
        for name, old in (("README.uk.md", "не підтримуються і не є метою"),
                          ("README.zh.md", "不受支持，也不是目标")):
            text = (ROOT / name).read_text()
            self.assertNotIn(old, text)
            self.assertIn("APPLEID=1", text)
            self.assertIn("APPLEID=0", text)
        status = (ROOT / "docs/munch/status.md").read_text()
        for needle in ("Apple ID / Face ID", "APPLEID=1", "sapd", "Secure Enclave",
                       "validation pending"):
            self.assertIn(needle, status)
        lic = (ROOT / "THIRD_PARTY_LICENSES.md").read_text()
        for needle in ("apple-auth-LICENSE", "mbedtls-LICENSE", "fpdec-LICENSE"):
            self.assertIn(needle, lic)
        legal_review = (ROOT / "docs/legal-review.md").read_text()
        for needle in ("apple-auth-LICENSE", "mbedtls-LICENSE", "fpdec-LICENSE"):
            self.assertIn(needle, legal_review)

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

    def test_nacd_vendored_source_and_license(self):
        nacd = ROOT / "userland/src/nacd/munch_nacd.mm"
        lic = ROOT / "userland/src/nacd/LICENSE"
        self.assertTrue(nacd.is_file(), nacd)
        self.assertTrue(lic.is_file(), lic)
        src = nacd.read_text(encoding="utf-8")
        for needle in ("SPDX-License-Identifier: GPL-3.0-or-later",
                       "tiann/iDroid", "AppleID",
                       "/private/var/nabu_auth/nacd",
                       "/var/log/munch_nacd.log",
                       "/var/log/munch_nacd.log.1",
                       "/private/var/nabu_auth/adi/state.json",
                       "hw_hex", "/absinthe-sign", "/absinthe-healthz", "/absinthe",
                       "AppleAccount_26A434",
                       "3ce4f8abcfadbd1728983b7f55b23098ef2ac14a3ea6f821d43e47dd79bbd145",
                       "4771992"):
            self.assertIn(needle, src)
        self.assertNotIn("/var/jb", src)
        self.assertNotIn("idroid-nacd", src)
        text = lic.read_text(encoding="utf-8")
        for needle in ("GPL-3.0-or-later", "GNU GENERAL PUBLIC LICENSE", "munch_nacd"):
            self.assertIn(needle, text)

    def test_mk_nacd_deps_script(self):
        script = ROOT / "tools/mk-nacd-deps.sh"
        self.assertTrue(script.is_file(), script)
        listed = subprocess.run(["git", "ls-files", "-s", "--", "tools/mk-nacd-deps.sh"],
                                cwd=str(ROOT), capture_output=True, text=True)
        self.assertTrue(listed.stdout.startswith("100755 "),
                        listed.stdout or listed.stderr)
        text = script.read_text(encoding="utf-8")
        for needle in ("NACD_DEPS", "xnu-deps/build/nacd",
                       "https://github.com/unicorn-engine/unicorn.git",
                       "d568885d64c89db5b9a722f0c1bef05aa92f84ca",
                       "https://github.com/WindySha/iOSStore.git",
                       "9883225cbacb7af257477d009eaa2ef1dda2abba",
                       "libunicorn_arm64.a", "libipa_nac_ios.a",
                       "USE_MAP_JIT", "PROT_EXEC", "llvm-ar", "llvm-ranlib", "xnu-clang",
                       "libtool", "PATH=\"$HOST_BIN:$PATH\"", "-DCMAKE_AR", "-DCMAKE_RANLIB",
                       "arm64-apple-ios16.5", "iPhoneOS16.5.sdk", "NACD_REBUILD",
                       "UNICORN_ARCH=aarch64", "BUILD_SHARED_LIBS=OFF",
                       "UNICORN_BUILD_TESTS=OFF", "UNICORN_INSTALL=OFF"):
            self.assertIn(needle, text)
        self.assertNotIn("arm64-apple-ios16.0", text)
        subprocess.run(["bash", "-n", str(script)], check=True)

    def test_nacd_launchdaemon_plist(self):
        import plistlib
        path = ROOT / "userland/org.munch.nacd.plist"
        self.assertTrue(path.is_file(), path)
        job = plistlib.loads(path.read_bytes())
        self.assertEqual(job["Label"], "org.munch.nacd")
        self.assertEqual(job["ProgramArguments"],
                         ["/redwood/sbin/munch_nacd", "--port", "19836",
                          "--state-dir", "/private/var/nabu_auth/nacd"])
        self.assertIs(job["RunAtLoad"], True)
        self.assertIs(job["KeepAlive"], True)
        self.assertEqual(job["UserName"], "root")
        self.assertEqual(job["StandardOutPath"], "/dev/console")
        self.assertEqual(job["StandardErrorPath"], "/dev/console")

    def test_nacd_build_sh_source_and_prebuilt(self):
        build = (ROOT / "userland/build.sh").read_text()
        start = build.index('if [ "$APPLEID" = 1 ]')
        block = build[start:build.index('if [ "${MUNCH_PASSCODE:-0}" = 1 ]', start)]
        for needle in ("munch_nacd", "nacd-LICENSE", "org.munch.nacd.plist",
                       "src/nacd/munch_nacd.mm", "tools/mk-nacd-deps.sh",
                       "libunicorn_arm64.a", "libipa_nac_ios.a",
                       "src/iOSStore/app/src/main/cpp", "-lz",
                       "-framework Foundation -framework Security -framework CoreFoundation"):
            self.assertIn(needle, block)
        self.assertIn("mkdir(\"/var/log\", 0755)", (ROOT / "userland/src/nacd/munch_nacd.mm").read_text())
        self.assertIn("install -m 0755 obj/munch_nacd root/sbin/munch_nacd", block)
        self.assertIn("install -m 0644 org.munch.nacd.plist root/LaunchDaemons/", block)
        nacd = block[block.index("munch_nacd"):]
        prebuilt_at = nacd.index('if [ -n "$PREBUILT" ]; then')
        else_at = nacd.index("\n\telse\n", prebuilt_at)
        prebuilt = nacd[prebuilt_at:else_at]
        source = nacd[else_at:]
        self.assertIn("../prebuilt/userland/nacd-LICENSE", prebuilt)
        self.assertIn("obj/munch_nacd", prebuilt)
        self.assertIn("root/share/appleid/", prebuilt)
        for forbidden in ("xnu-clang++", "ldid", "NACD", "libunicorn_arm64.a",
                          "libipa_nac_ios.a", "../xnu-deps/build/nacd"):
            self.assertNotIn(forbidden, prebuilt)
        self.assertIn("xnu-clang++", source)
        self.assertIn("ldid", source)
        self.assertIn("-miphoneos-version-min=16.5", source)
        self.assertIn("NACD=${NACD_DEPS:-../xnu-deps/build/nacd}", source)
        self.assertIn("cp src/nacd/LICENSE obj/nacd-LICENSE", source)
        self.assertIn("cp src/nacd/LICENSE root/share/appleid/nacd-LICENSE", source)

    def test_nacd_kit_build_and_guards(self):
        kit = (ROOT / "devices/munch/kit/build-kit.sh").read_text()
        self.assertIn("run nacd-deps bash tools/mk-nacd-deps.sh", kit)
        self.assertLess(kit.index("run appleid-deps bash tools/mk-appleid-deps.sh"),
                        kit.index("run nacd-deps bash tools/mk-nacd-deps.sh"))
        self.assertLess(kit.index("run nacd-deps bash tools/mk-nacd-deps.sh"),
                        kit.index("bash userland/build.sh"))
        self.assertIn("AppleAccount_26A434", kit)
        self.assertNotIn("tools/sapd", kit)
        self.assertNotIn("sap-assets", kit)
        mk = (ROOT / "tools/make-kit.sh").read_text()
        self.assertIn("AppleAccount_26A434", mk)
        self.assertIn("-name 'AppleAccount_26A434'", mk)

    def test_appleaccount16_local_nac_client(self):
        src = (ROOT / "userland/src/appleid/munch_appleaccount16.m").read_text()
        for needle in ("/private/var/nabu_auth/nac_signer.conf", "nabu_read_nac_conf",
                       "127.0.0.1", "19836", "/absinthe-sign",
                       "Content-Type: application/octet-stream",
                       "X-MMe-Nas-Qualify", "base64EncodedStringWithOptions",
                       "NABU AA16 hardware-signing nacd=1 bytes=%lu",
                       "NABU AA16 hardware-signing nacd=0",
                       "original_absinthe_sign",
                       "_additionalAbsintheHeadersForData:withFlowID:completion:",
                       "signatureForURLRequest:",
                       "signatureForURLRequest:completionHandler:",
                       "absinthe_headers_flow", "ak_absinthe_sig_req",
                       "_additionalAbsintheHeadersForRequest:completion:",
                       "absinthe_headers_request", "hdrreq-call", "hdrreq-nacd",
                       "nabu_hook_abs_request_classes", "hdrflow-nacd", "ak-sign-nacd", "final-shape",
                       "login-req nasq=", "login-resp status="):
            self.assertIn(needle, src)
        # No NSURLSession anywhere in the file: the local NAC client uses plain
        # POSIX loopback sockets (the pre-existing session hooks resolve their
        # classes at runtime so no session call is added).
        self.assertNotIn("NSURLSession", src)

    def test_nacd_licenses_and_docs(self):
        lic = (ROOT / "THIRD_PARTY_LICENSES.md").read_text()
        for needle in ("iOSStore", "Unicorn", "munch_nacd", "AppleAccount_26A434"):
            self.assertIn(needle, lic)
        allow = (ROOT / "tools/provenance.allow").read_text()
        self.assertIn("userland/src/nacd/", allow)
        readme = (ROOT / "tools/appleid/README.md").read_text()
        for needle in ("munch_nacd", "19836", "/absinthe-sign", "mk-nacd-deps.sh"):
            self.assertIn(needle, readme)
        self.assertIn("munch_nacd", (ROOT / "devices/munch/kit/README.md").read_text())
        self.assertIn("NAC", (ROOT / "CHANGELOG.md").read_text())
        self.assertIn("NAC", (ROOT / "README.md").read_text())
        self.assertIn("munch_nacd", (ROOT / "docs/legal-review.md").read_text())

    def test_console_diagnostics_cover_aa_and_akd(self):
        header = (ROOT / "userland/src/appleid/nabu_console_log.h").read_text()
        for needle in ("nabu_console_log", "/dev/console", "%{public}", "O_CLOEXEC"):
            self.assertIn(needle, header)
        aa = (ROOT / "userland/src/appleid/munch_appleaccount16.m").read_text()
        for needle in ('#include "nabu_console_log.h"', "NABU_AA_OS_LOG(fmt, ...)",
                       "nabu_console_log(\"NABU AA16 \"", "nabu_install_late_absinthe_hooks",
                       "nabu_aa_image_added", "_dyld_register_func_for_add_image",
                       "late-hook=absHdrFlow", "late-hook=akSync", "late-hook=akAsync",
                       "req-url method=", "resp-header name=", "final-all-header name=",
                       "request-field name=", "wire-summary", "req-done class=",
                       "resp-summary status=", "login-req nasq=", "login-resp status="):
            self.assertIn(needle, aa)
        # The only remaining os_log(OS_LOG_DEFAULT, is inside the console-mirror macro itself.
        self.assertEqual(aa.count("os_log(OS_LOG_DEFAULT,"), 1)
        akd = (ROOT / "userland/src/appleid/munch_akd16.m").read_text()
        for needle in ('#include "nabu_console_log.h"', "NABU_AKD_OS_LOG(fmt, ...)",
                       "nabu_console_log(\"NABU AKD16 \"", "req-add-anisette ok=",
                       "nabu_akd_nac_sign", "/absinthe-sign", "ak-sign-call",
                       "ak-sign-nacd ok bytes=", "ak-sign-async-call",
                       "install_akd_absinthe_hooks", "AKAbsintheSigner",
                       "signatureForURLRequest:", "signatureForURLRequest:completionHandler:",
                       "absinthe-installed sync="):
            self.assertIn(needle, akd)
        self.assertEqual(akd.count("os_log(OS_LOG_DEFAULT,"), 1)


if __name__ == "__main__":
    unittest.main()
