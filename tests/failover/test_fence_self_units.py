#!/usr/bin/env python3
"""fence-self default unit names must name real unit files (#2147).

A wrong default fails under sudo (env overrides are ignored there), so the
clock would keep ticking on a fenced host.
"""
import os, re, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FENCE_SELF = os.path.join(ROOT, "modules", "failover", "fence-self")
UNIT_DIRS = ["modules/clock", "modules/hub"]


class T(unittest.TestCase):
    def test_default_units_exist_in_repo(self):
        src = open(FENCE_SELF).read()
        units = re.findall(r'"systemctl stop ([\w@.-]+)"', src)
        self.assertEqual(len(units), 2, units)
        for u in units:
            found = any(os.path.exists(os.path.join(ROOT, d, u)) for d in UNIT_DIRS)
            self.assertTrue(found, "no unit file in repo for " + u)

    def test_doc_header_matches_code(self):
        src = open(FENCE_SELF).read()
        for u in re.findall(r'"systemctl stop ([\w@.-]+)"', src):
            self.assertIn("(systemctl stop %s)" % u, src)


if __name__ == "__main__":
    unittest.main()
