"""Tests for the draft ask cap of start-planner-run (#4039).
Run: python3 -I tests/runner/test_planner_draft_ask.py
Fake planner-ticks.jsonl histories; no draft runs."""
import json
from importlib.machinery import SourceFileLoader
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
START = os.path.join(REPO, "modules", "runner", "start-planner-run")
mod = SourceFileLoader("spr_ask", START).load_module()


class T(unittest.TestCase):
    def setUp(self):
        self.sd = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.sd, True)

    def rows(self, *rows):
        with open(os.path.join(self.sd, "planner-ticks.jsonl"), "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")

    def posted(self, item_s, n=5):
        return [{"result": "posted", "draft_s": item_s * 3, "item_s": item_s,
                 "ask": 3, "keys": ["a", "b", "c"]} for _ in range(n)]

    def test_no_history_keeps_ask(self):
        self.assertEqual(mod.cap_ask(10, self.sd), 10)

    def test_few_rows_keep_ask(self):
        self.rows(*self.posted(500, n=4))
        self.assertEqual(mod.cap_ask(10, self.sd), 10)

    def test_fast_items_keep_ask(self):
        self.rows(*self.posted(20))
        self.assertEqual(mod.cap_ask(10, self.sd), 10)

    def test_slow_items_lower_ask(self):
        # 0.7 * 1500 = 1050 s budget; 225 s per item -> 4 items
        self.rows(*self.posted(225))
        self.assertEqual(mod.cap_ask(10, self.sd), 4)

    def test_uses_p90_not_mean(self):
        rows = self.posted(100, n=9) + self.posted(500, n=1)
        self.rows(*rows)  # nearest-rank p90 of 10 values = 9th = 100
        self.assertEqual(mod.cap_ask(20, self.sd), 10)
        self.rows(*(self.posted(100, n=8) + self.posted(500, n=2)))
        self.assertEqual(mod.cap_ask(20, self.sd), 2)  # 9th value = 500

    def test_timeout_halves_last_ask(self):
        self.rows({"result": "error", "draft_s": 1500, "ask": 8,
                   "why": "draft timed out after 1500 s (feed 1 bytes)"})
        self.assertEqual(mod.cap_ask(10, self.sd), 4)

    def test_halving_only_right_after_timeout(self):
        self.rows({"result": "error", "draft_s": 1500, "ask": 8,
                   "why": "draft timed out after 1500 s (feed 1 bytes)"},
                  {"result": "posted", "draft_s": 100, "ask": 4,
                   "keys": ["a"]})
        self.assertEqual(mod.cap_ask(10, self.sd), 10)

    def test_one_item_is_the_floor(self):
        self.rows(*self.posted(5000))
        self.assertEqual(mod.cap_ask(10, self.sd), 1)
        self.rows({"result": "error", "draft_s": 1500, "ask": 1,
                   "why": "draft timed out after 1500 s (feed 1 bytes)"})
        self.assertEqual(mod.cap_ask(10, self.sd), 1)

    def test_never_raises_ask(self):
        self.rows({"result": "error", "draft_s": 1500, "ask": 40,
                   "why": "draft timed out after 1500 s (feed 1 bytes)"})
        self.assertEqual(mod.cap_ask(3, self.sd), 3)

    def test_log_row_records_ask_and_seconds_per_item(self):
        mod.log_row(self.sd, "posted", keys=["a", "b", "c"], draft_s=600,
                    ask=5)
        r = mod.read_tick_rows(self.sd)[0]
        self.assertEqual((r["ask"], r["item_s"]), (5, 200))

    def test_log_row_no_item_s_without_posted_items(self):
        mod.log_row(self.sd, "empty", draft_s=600, ask=5)
        self.assertNotIn("item_s", mod.read_tick_rows(self.sd)[0])


if __name__ == "__main__":
    unittest.main()
