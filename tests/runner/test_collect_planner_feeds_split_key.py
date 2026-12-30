"""#4228: the split hold reads the planner key from the router's
"[draft KEY]" tail (the item's Why line), not the first word after
"skipped: " (an item titled "PR 3583 part A" gave the key "PR").
Run: python3 -I tests/runner/test_collect_planner_feeds_split_key.py"""
import os
import sys
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
FEEDS = os.path.join(HERE, "..", "..", "modules", "runner",
                     "collect-planner-feeds")


def load(log):
    m = SourceFileLoader("cpf", FEEDS).load_module()
    m.run = lambda *a, **k: log
    return m


class T(unittest.TestCase):
    def test_key_from_why_line(self):
        m = load("split #5: overlap with an open PR, skipped: PR 3583 "
                 "part A (part of #9): a.py (PR 3583) [draft dl-9188c3f1]\n")
        self.assertEqual(m.split_prs(), {"dl-9188c3f1": {"3583"}})

    def test_title_word_is_not_the_key(self):
        m = load("split #5: overlap with an open PR, skipped: PR 3583 "
                 "part A (part of #9): a.py (PR 3583) [draft dl-9188c3f1]\n")
        self.assertNotIn("PR", m.split_prs())

    def test_old_line_without_tail_still_read(self):
        m = load("split #5: overlap with an open PR, skipped: "
                 "dl-aaaa0009: a.py (PR 77)\n")
        self.assertEqual(m.split_prs(), {"dl-aaaa0009": {"77"}})


if __name__ == "__main__":
    unittest.main()
