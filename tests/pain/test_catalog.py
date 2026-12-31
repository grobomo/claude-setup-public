#!/usr/bin/env python3
"""Pain catalog checks (#1763). usage: python3 -I tests/pain/test_catalog.py

Every wiki/rca page has a catalog row and a signal row; every runbook exists as
an executable script; the catalog agrees with the hand-written owners below and
with tests/pain/rca-signals.json; every signal is a valid contract Pain body.
"""
import glob, json, os, re, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
CAT = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))
SIG = json.load(open(os.path.join(ROOT, "tests", "pain", "rca-signals.json")))["rcas"]
PAIN = json.load(open(os.path.join(ROOT, "modules", "hub", "contract", "hub-api.json")))["types"]["Pain"]
PY = {"string": str, "integer": int}

# Spelled out by hand, not read from the catalog: a catalog edit must turn this red.
OWNERS = {
    "0001": "ingest", "0002": "tests", "0003": "relay", "0004": "tests", "0005": "merger",
    "0006": "sync", "0007": "sync", "0008": "tests", "0009": "runner", "0010": "hub-owner",
    "0011": "ingest", "0012": "tests", "0013": "ingest", "0014": "sync", "0015": "log-role",
    "0016": "ingest", "0017": "ingest", "0018": "dispatcher", "0019": "merger", "0020": "dispatcher",
    "0021": "limiter", "0022": "sync", "0023": "reviewer", "0024": "sync", "0025": "ingest",
    "0026": "ingest", "0027": "merger", "0028": "runner", "0029": "merger", "0030": "merger",
    "0031": "limiter", "0032": "merger", "0033": "runner", "0034": "runner", "0035": "runner",
    "0036": "runner",
    "0037": "merger", "0038": "dispatcher",
    "0039": "ingest",
    "0040": "relay",
    "0041": "limiter",
    "0042": "ingest",
    "0043": "merger",
    "0045": "runner",
    "0048": "merger",
    "0049": "tests",
    "0047": "dispatcher",
    "0050": "dispatcher",
    "0051": "ingest",
    "0044": "limiter",
    "0046": "ingest",
    "0052": "ingest",
    "0053": "planner",
    "0054": "planner",
    "0055": "planner",
    "0056": "merger",
    "0057": "ingest",
    "0058": "dispatcher",
    "0064": "runner",
    "0059": "dispatcher",
    "0060": "ingest",
    "0061": "tests",
    "0062": "tests",
    "0063": "dispatcher",
    "0065": "ingest",
    "0066": "ingest",
    "0067": "ingest",
    "0068": "planner",
    "0069": "planner",
    "0070": "tests",
    "0071": "tests",
    "0072": "limiter",
    "0073": "tests",
    "0074": "ingest",
    "0075": "ingest",
    "0077": "ingest",
    "0079": "limiter",
    "0080": "ingest",
    "0081": "ingest",
    "0082": "planner",
    "0083": "ingest",
    "0084": "sync",
    "0085": "limiter",
    "0087": "runner",
    "0088": "runner",
    "0089": "limiter",
    "0090": "ingest",
    "0091": "limiter",
    "0092": "merger",
    "0093": "ingest", "0094": "ingest",
    "0095": "merger",
    "0096": "ingest",
    "0097": "limiter",
    "0098": "tests",
    "0099": "merger",
    "0100": "runner",
    "0101": "planner",
    "0102": "limiter",
    "0103": "merger",
    "0104": "limiter",
    "0105": "sync",
    "0106": "ingest",
    "0107": "planner",
    "0108": "limiter",
    "0109": "ingest",
    "0110": "tests",
}


def rca_numbers():
    return sorted(re.match(r"(\d{4})-", os.path.basename(p)).group(1)
                  for p in glob.glob(os.path.join(ROOT, "wiki", "rca", "[0-9][0-9][0-9][0-9]-*.md")))


class Catalog(unittest.TestCase):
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
