#!/usr/bin/env python3
"""Pain catalog tests (#1763): every RCA has a row, runbooks exist,
signals fit the contract. usage: python3 -I tests/pain/test_catalog.py"""
import glob, importlib.util, json, os, re, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
CAT = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))
SIGNALS = json.load(open(os.path.join(ROOT, "tests", "pain", "rca-signals.json")))
RCAS = sorted(int(os.path.basename(f)[:4]) for f in glob.glob(os.path.join(ROOT, "wiki", "rca", "0*.md")))
FIELDS = {"rcas": list, "owner": str, "runbook": str, "fixes_cause": str, "sensor": str,
          "settle_s": int, "deadline_min": int, "severity": int, "groupable": bool}


class Catalog(unittest.TestCase):
    def test_every_rca_page_has_a_row(self):
        rows = {n for k in CAT["kinds"].values() for n in k["rcas"]}
        self.assertEqual(sorted(set(RCAS) - rows), [], "RCA page without a catalog row")
        self.assertEqual(sorted(rows - set(RCAS)), [], "catalog row names a missing RCA page")

    def test_an_rca_belongs_to_one_kind(self):
        seen = [n for k in CAT["kinds"].values() for n in k["rcas"]]
        self.assertEqual(len(seen), len(set(seen)))

    def test_row_fields(self):
        for name, row in CAT["kinds"].items():
            self.assertRegex(name, r"^[a-z][a-z_]*$")
            self.assertEqual(set(row), set(FIELDS), name)
            for f, t in FIELDS.items():
                self.assertIsInstance(row[f], t, name + "." + f)
            self.assertIn(row["severity"], (1, 2, 3), name)
            self.assertIn(row["fixes_cause"], ("y", "n"), name)
            self.assertGreaterEqual(row["settle_s"], 0, name)
            self.assertGreater(row["deadline_min"], 0, name)

    def test_runbooks_exist_as_scripts(self):
        for name in CAT["runbooks"]:
            p = os.path.join(ROOT, "modules", "pain", "runbooks", name)
            self.assertTrue(os.access(p, os.X_OK), "no runbook script " + name)
        for name, row in CAT["kinds"].items():
            self.assertIn(row["runbook"], CAT["runbooks"], name)

    def test_no_stray_runbook_scripts(self):
        have = set(os.listdir(os.path.join(ROOT, "modules", "pain", "runbooks")))
        self.assertEqual(have, set(CAT["runbooks"]))

    def test_runbook_that_cannot_fix_is_diagnose_only(self):
        for name, row in CAT["kinds"].items():
            if row["fixes_cause"] == "n":
                self.assertEqual(row["runbook"], "diagnose-only", name)

    def test_storm_threshold(self):
        self.assertGreater(CAT["storm"]["cases"], 0)
        self.assertGreater(CAT["storm"]["window_min"], 0)


class Signals(unittest.TestCase):
    def test_one_signal_per_rca_page(self):
        self.assertEqual(sorted(s["rca"] for s in SIGNALS), RCAS)

    def test_expected_owner_and_runbook_spelled_out(self):
        # expected values live in rca-signals.json, not read back from the
        # catalog, so a catalog edit shows up as a red test (plan, E1)
        for s in SIGNALS:
            row = CAT["kinds"][s["expect"]["kind"]]
            self.assertIn(s["rca"], row["rcas"], s["rca"])
            self.assertEqual(s["signal"]["kind"], s["expect"]["kind"])
            self.assertEqual(row["owner"], s["expect"]["owner"], "owner of RCA %04d" % s["rca"])
            self.assertEqual(row["runbook"], s["expect"]["runbook"], "runbook of RCA %04d" % s["rca"])

    def test_signals_are_accepted_by_the_stub(self):
        spec = importlib.util.spec_from_file_location("hub_stub", os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"))
        stub = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(stub)
        contract = json.load(open(stub.CONTRACT))
        hub = stub.Hub(contract, stub.Clock(), True)
        for s in SIGNALS:
            body = dict(s["signal"], text="rca %04d" % s["rca"], fingerprint="fp-%04d" % s["rca"])
            st, out = hub.handle("POST", "/pain", {}, {"X-Agent-Token": "t"}, json.dumps(body).encode())
            self.assertEqual(st, 201, (s["rca"], out))
            self.assertEqual(out["subjects"], [s["signal"]["subject"]])
            self.assertLessEqual(len(s["signal"]["evidence"]), 2000)


if __name__ == "__main__":
    unittest.main()
