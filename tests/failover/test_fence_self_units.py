#!/usr/bin/env python3
"""fence-self, promote and takeback default unit names must name real unit files (#2147, #2185).

A wrong default fails under sudo (env overrides are ignored there), so the
clock would keep ticking on a fenced host.
"""
import os, re, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FENCE_SELF = os.path.join(ROOT, "modules", "failover", "fence-self")
SCRIPTS = [FENCE_SELF, os.path.join(ROOT, "modules", "failover", "promote"),
           os.path.join(ROOT, "modules", "restore", "takeback")]
UNIT_DIRS = ["modules/clock", "modules/hub"]


def rd(p):
    with open(p) as f:
        return f.read()


class T(unittest.TestCase):
    def test_default_units_exist_in_repo(self):
        src = rd(FENCE_SELF)
        units = re.findall(r'"systemctl stop ([\w@.-]+)"', src)
        self.assertEqual(len(units), 2, units)
        for u in units:
            found = any(os.path.exists(os.path.join(ROOT, d, u)) for d in UNIT_DIRS)
            self.assertTrue(found, "no unit file in repo for " + u)

    def test_promote_and_takeback_default_units_exist(self):
        for path in SCRIPTS[1:]:
            src = rd(path)
            units = re.findall(r'"systemctl (?:start|stop) ([\w@.-]+)"', src)
            self.assertTrue(units, path)
            for u in units:
                found = any(os.path.exists(os.path.join(ROOT, d, u)) for d in UNIT_DIRS)
                self.assertTrue(found, "no unit file in repo for %s (%s)" % (u, path))

    def test_doc_header_matches_code(self):
        for path in (SCRIPTS[0], SCRIPTS[2]):
            src = rd(path)
            for v, u in re.findall(r'"systemctl (start|stop) ([\w@.-]+)"', src):
                self.assertIn("systemctl %s %s" % (v, u), " ".join(src.split("import")[0].split()))


if __name__ == "__main__":
    unittest.main()
