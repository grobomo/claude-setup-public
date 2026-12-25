#!/usr/bin/env python3
"""Pain scorer tick (#3124). usage: python3 -I tests/pain/test_pain_scorer_tick.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SC = os.path.join(HERE, "..", "..", "modules", "pain", "scorer")
sys.path.insert(0, SC)
import pain_chain as C  # noqa: E402

TICK = os.path.join(SC, "tick.py")
PRS = [{"number": 1, "title": "a", "mergedAt": "2026-12-01T00:00:00Z"},
       {"number": 2, "title": "Revert a", "mergedAt": "2026-12-02T00:00:00Z"},
       {"number": 3, "title": "open", "mergedAt": None}]


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.prs = os.path.join(self.d, "prs.json")
        json.dump(PRS, open(self.prs, "w"))
        self.chain = os.path.join(self.d, "chain.log")

    def run_tick(self):
        return subprocess.run([sys.executable, "-I", TICK, "--state", self.d,
                               "--prs", self.prs], capture_output=True, text=True)

    def lines(self):
        return [json.loads(l) for l in open(self.chain)]

    def test_two_ticks(self):
        self.assertEqual(self.run_tick().returncode, 0)
        self.assertEqual(self.run_tick().returncode, 0)
        ls = self.lines()
        self.assertEqual([l["data"]["seq"] for l in ls], [1, 2])
        self.assertEqual((ls[0]["data"]["merged"], ls[0]["data"]["reverted"]), (2, 1))
        self.assertEqual(C.verify(self.chain), (True, None))

    def test_edited_chain_refused(self):
        self.run_tick(); self.run_tick()
        t = open(self.chain).read().replace('"merged":2', '"merged":9', 1)
        open(self.chain, "w").write(t)
        r = self.run_tick()
        self.assertEqual(r.returncode, 1)
        self.assertEqual(open(self.chain).read(), t)

    def test_bad_pr_list(self):
        open(self.prs, "w").write("not json")
        self.assertEqual(self.run_tick().returncode, 2)
        self.assertFalse(os.path.exists(self.chain))


if __name__ == "__main__":
    unittest.main()
