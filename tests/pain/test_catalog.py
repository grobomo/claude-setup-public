#!/usr/bin/env python3
"""Pain catalog checks (#1763). usage: python3 -I tests/pain/test_catalog.py

Every wiki/rca page has a catalog row and a signal row; every runbook exists as
an executable script; the catalog agrees with the owner in each modules/pain/rcas.d file and
with the signals in modules/pain/rcas.d; every signal is a valid contract Pain body.
"""
import glob, json, os, re, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import rcas_loader
CAT = rcas_loader.catalog()
SIG = rcas_loader.signals()
OWNERS = rcas_loader.owners()
PAIN = json.load(open(os.path.join(ROOT, "modules", "hub", "contract", "hub-api.json")))["types"]["Pain"]
PY = {"string": str, "integer": int}



def rca_numbers():
    return sorted(re.match(r"(\d{4})-", os.path.basename(p)).group(1)
                  for p in glob.glob(os.path.join(ROOT, "wiki", "rca", "[0-9][0-9][0-9][0-9]-*.md")))


class Catalog(unittest.TestCase):
    def test_no_rca_map_in_the_old_files(self):
        """#4480: an RCA row goes in modules/pain/rcas.d, not back in these."""
        with open(os.path.join(ROOT, "modules", "pain", "catalog.json")) as f:
            self.assertNotIn("rcas", json.load(f), "put the row in modules/pain/rcas.d/NNNN.json")
        old = os.path.join(ROOT, "tests", "pain", "rca-signals.json")
        self.assertFalse(os.path.exists(old), "rca-signals.json is gone; use rcas.d")
        with open(os.path.abspath(__file__)) as f:
            self.assertIsNone(re.search(r"^OWNERS\s*=\s*\{", f.read(), re.M), "owner goes in rcas.d")

    def test_every_rca_has_rows(self):
        nums = rca_numbers()
        self.assertGreaterEqual(len(nums), 33)
        for table, rows in (("catalog rcas", CAT["rcas"]), ("rca-signals", SIG), ("OWNERS", OWNERS)):
            self.assertEqual([n for n in nums if n not in rows], [], "missing in " + table)
            self.assertEqual([n for n in rows if n not in nums], [], "stale in " + table)

    def test_rca_kinds_exist(self):
        for n, r in CAT["rcas"].items():
            self.assertIn(r["kind"], CAT["kinds"], n)
            self.assertIn(r["fixes_cause"], ("y", "n"), n)

    def test_runbook_doesnt_hide_symptom(self):
        # a runbook that would not fix the cause sends the kind straight to diagnosis
        for n, r in CAT["rcas"].items():
            if r["fixes_cause"] == "n":
                self.assertEqual(CAT["kinds"][r["kind"]]["runbook"], "diagnose-only", n)

    def test_every_runbook_is_a_script(self):
        used = {k["runbook"] for k in CAT["kinds"].values()} | {CAT["unknown_kind"]["runbook"]}
        self.assertEqual(sorted(used - set(CAT["runbooks"])), [])
        for name in CAT["runbooks"]:
            p = os.path.join(ROOT, "modules", "pain", "runbooks", name)
            self.assertTrue(os.path.isfile(p) and os.access(p, os.X_OK), name)

    def test_kind_fields(self):
        for k, v in CAT["kinds"].items():
            self.assertEqual(sorted(v), ["deadline_min", "groupable", "owner", "runbook",
                                         "sensor", "settle_s", "severity", "tag"], k)
            self.assertIn(v["tag"], ("safety", "noise"), k)
            self.assertIn(v["severity"], (1, 2, 3), k)
            self.assertGreater(v["deadline_min"], 0, k)

    def test_safety_kinds(self):
        # spelled out by hand: a catalog edit must turn this red
        safety = {"data_wiped", "resource_oom", "main_red", "guard_refused", "unchecked_push",
                  "unsaved_work", "verdict_invalid", "producer_stale", "master_log_health",
                  "predictor_drift", "canary_touched", "chain_unsealed",
                  "detached_job_stale"}
        self.assertEqual({k for k, v in CAT["kinds"].items() if v["tag"] == "safety"}, safety)

    def test_catalog_matches_signals_and_owners(self):
        for n, s in SIG.items():
            kind = CAT["rcas"][n]["kind"]
            row = CAT["kinds"][kind]
            self.assertEqual(s["expect"], {"kind": kind, "owner": row["owner"], "runbook": row["runbook"]}, n)
            self.assertEqual(s["signal"]["kind"], kind, n)
            self.assertEqual(row["owner"], OWNERS[n], n)

    def test_signals_are_valid_pain_bodies(self):
        props = PAIN["properties"]
        for n, s in SIG.items():
            b = s["signal"]
            self.assertEqual([k for k in b if k not in props], [], n)
            self.assertEqual([k for k in PAIN["required"] if k not in b], [], n)
            for k, v in b.items():
                self.assertIsInstance(v, PY[props[k]["type"]], n + "." + k)
            self.assertLessEqual(len(b["evidence"]), 2000, n)


if __name__ == "__main__":
    unittest.main(verbosity=1)
