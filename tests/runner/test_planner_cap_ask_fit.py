"""cap_ask fits fixed + per-item draft time (dl-ae470ce3, #1728).
Run: python3 -I tests/runner/test_planner_cap_ask_fit.py"""
import json
from importlib.machinery import SourceFileLoader
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner",
                     "start-planner-run")
mod = SourceFileLoader("spr_fit", START).load_module()


def row(n, s, why="", ask=None):
    return {"result": "posted", "draft_s": s, "ask": ask or n,
            "keys": ["k%d" % i for i in range(n)], "why": why}


class T(unittest.TestCase):
    def setUp(self):
        self.sd = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.sd, True)

    def rows(self, rows):
        with open(os.path.join(self.sd, "planner-ticks.jsonl"), "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")

    def test_ratchet_escapes(self):
        r = [row(1, 766), row(1, 954), row(1, 800), row(3, 920),
             row(5, 940), row(7, 1000), row(9, 1050), row(1, 780)]
        self.rows(r)
        self.assertGreaterEqual(mod.cap_ask(10, self.sd), 8)

    def test_evidence_rows_cap_is_budget_bound(self):
        """#4189: the RCA 0068 rows (1 item 766 s, 3-9 items 920-1280 s)
        fit about 700 s + 60 s per item. ASK_BUDGET * DRAFT_TIMEOUT_S is
        1050 s, so the fit gives 5, not 8: the card's cap >= 8 target is
        NOT met at ASK_BUDGET 0.7 (8 items would plan for about 1200 s,
        80 percent of the timeout; raising the budget is a decision).
        The cap still escapes the ratchet at 1."""
        self.rows([row(1, 766), row(3, 920), row(5, 1000), row(7, 1100),
                   row(9, 1280), row(1, 780)])
        self.assertIn(mod.cap_ask(10, self.sd), (5, 6))

    def test_only_ones_probes_two(self):
        self.rows([row(1, 800) for _ in range(5)])
        self.assertEqual(mod.cap_ask(10, self.sd), 2)

    def test_timeout_halves(self):
        r = [row(1, 766), row(3, 920), row(5, 940), row(7, 1000),
             row(9, 1050), row(8, 1500, "draft timed out", ask=8)]
        self.rows(r)
        self.assertLessEqual(mod.cap_ask(10, self.sd), 4)

    def test_floor_one(self):
        self.rows([row(1, 2000), row(5, 4000), row(2, 3000),
                   row(3, 3500), row(4, 3800)])
        self.assertEqual(mod.cap_ask(10, self.sd), 1)


if __name__ == "__main__":
    unittest.main()
