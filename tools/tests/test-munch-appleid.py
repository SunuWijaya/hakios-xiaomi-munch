#!/usr/bin/env python3
"""Static wiring checks for the munch Apple ID by default build."""
import pathlib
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


if __name__ == "__main__":
    unittest.main()
