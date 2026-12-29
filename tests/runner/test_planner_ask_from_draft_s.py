"""Ask cap from draft_s and keys, no item_s (#4120).
Run: python3 -I tests/runner/test_planner_ask_from_draft_s.py"""
import json
from importlib.machinery import SourceFileLoader
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
START = os.path.join(HERE, "..", "..", "modules", "runner",
                     "start-planner-run")
mod = SourceFileLoader("spr_ask2", START).load_module()


class T(unittest.TestCase):
    def setUp(self):
        self.sd = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.sd, True)

    def rows(self, rows):
        with open(os.path.join(self.sd, "planner-ticks.jsonl"), "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")

    def old(self, result="posted", n=5, per=225):
        return [{"result": result, "draft_s": per * 3, "ask": 3,
                 "keys": ["a", "b", "c"]} for _ in range(n)]

    def test_rows_without_item_s_lower_ask(self):
        self.rows(self.old())  # 1050 s / 225 s = 4
        self.assertEqual(mod.cap_ask(10, self.sd), 4)

    def test_non_posted_rows_count(self):
        self.rows(self.old("post-timeout", 3) + self.old("refused", 2))
        self.assertEqual(mod.cap_ask(10, self.sd), 4)

    def test_rows_without_keys_ignored(self):
        r = self.old(n=4) + [{"result": "error", "draft_s": 900, "keys": []}]
        self.rows(r)
        self.assertEqual(mod.cap_ask(10, self.sd), 10)

    def test_under_min_rows_keeps_ask(self):
        self.rows(self.old(n=4))
        self.assertEqual(mod.cap_ask(10, self.sd), 10)


if __name__ == "__main__":
    unittest.main()
