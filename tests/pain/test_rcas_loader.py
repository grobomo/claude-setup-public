#!/usr/bin/env python3
"""rcas_loader merges modules/pain/rcas.d to the maps of before (#4480).
usage: python3 -I tests/pain/test_rcas_loader.py
Compares the merged catalog rcas, signals and owners with the three old
files at the base commit (BASE, read with git show; skipped if git or the
commit is missing, e.g. a shallow clone). Rows added after BASE are allowed.
"""
import ast, json, os, re, subprocess, sys, tempfile, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import rcas_loader  # noqa: E402

BASE = "92fdc0e3c9b47ca610cb5375371a526c7a9ce705"


def old(path):
    r = subprocess.run(["git", "-C", ROOT, "show", "%s:%s" % (BASE, path)],
                       capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


class Loader(unittest.TestCase):
    def test_equal_to_the_old_maps(self):
        cat, sig, tc = (old("modules/pain/catalog.json"), old("tests/pain/rca-signals.json"),
                        old("tests/pain/test_catalog.py"))
        if None in (cat, sig, tc):
            self.skipTest("base commit not available")
        want_cat = json.loads(cat)["rcas"]
        want_sig = json.loads(sig)["rcas"]
        m = re.search(r"^OWNERS = \{.*?^\}\n", tc, re.S | re.M)
        want_own = ast.literal_eval(m.group(0)[len("OWNERS = "):])
        for name, want, got in (("catalog", want_cat, rcas_loader.catalog_rcas()),
                                ("signals", want_sig, rcas_loader.signals()),
                                ("owners", want_own, rcas_loader.owners())):
            self.assertGreater(len(want), 100, name)
            self.assertEqual({n: got.get(n) for n in want}, want, name)

    def test_catalog_has_rcas_key(self):
        self.assertEqual(rcas_loader.catalog()["rcas"], rcas_loader.catalog_rcas())

    def test_bad_name_refused(self):
        with tempfile.TemporaryDirectory() as d:
            open(os.path.join(d, "x.json"), "w").write("{}")
            with self.assertRaises(ValueError):
                rcas_loader.rows(d)

    def test_every_file_has_all_four_parts(self):
        for n, r in rcas_loader.rows().items():
            self.assertEqual(sorted(r), ["catalog", "expect", "owner", "signal"], n)


if __name__ == "__main__":
    unittest.main(verbosity=1)
