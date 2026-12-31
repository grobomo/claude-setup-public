#!/usr/bin/env python3
"""rcas_loader merges modules/pain/rcas.d to the maps of before (#4480).
usage: python3 -I tests/pain/test_rcas_loader.py
Compares the merged catalog rcas, signals and owners with the three old
maps stored in fixtures/old-rca-maps.json (copied once from the commit
before the split with git show; no git needed, never skipped). Rows
added after the split are allowed.
"""
import json, os, sys, tempfile, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import rcas_loader  # noqa: E402

FIX = os.path.join(ROOT, "tests", "pain", "fixtures", "old-rca-maps.json")


class Loader(unittest.TestCase):
    def test_equal_to_the_old_maps(self):
        fx = json.load(open(FIX))
        want_cat, want_sig, want_own = fx["catalog"], fx["signals"], fx["owners"]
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
