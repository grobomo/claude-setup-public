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
