"""#4835: a delegate naming a card by number, whose board card has a
p0-of-* label, is in the supply band (no text tag needed).
Run: python3 -I tests/runner/test_collect_planner_feeds_p0_number.py"""
import json
import os
import tempfile
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
FEEDS = os.path.join(HERE, "..", "..", "modules", "runner",
                     "collect-planner-feeds")
CARDS = [{"number": 4693, "state": "OPEN", "status": "Queued",
          "title": "t", "labels": ["p0-of-3"]},
         {"number": 5000, "state": "OPEN", "status": "Queued",
          "title": "u", "labels": []}]
ROWS = [{"key": "dl-plain", "text": "Plan: tidy a page (#5000)"},
        {"key": "dl-3924fc08", "text": "PR 4199 (#4693)"}]


class T(unittest.TestCase):
    def run_feed(self, cards):
        m = SourceFileLoader("cpf3", FEEDS).load_module()
        m.built_keys = lambda: set()
        m.posted_keys = lambda: {}
        m.run = lambda name, **k: json.dumps(cards)
        m.src_cards(None)
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        with open(os.path.join(t.name, "delegate.jsonl"), "w") as f:
            for r in ROWS:
                f.write(json.dumps(r) + "\n")
        return [r["key"] for r in m.src_delegate(t.name)]

    def test_p0_number_first(self):
        self.assertEqual(self.run_feed(CARDS), ["dl-3924fc08", "dl-plain"])

    def test_no_label_no_move(self):
        self.assertEqual(self.run_feed(CARDS[1:]),
                         ["dl-plain", "dl-3924fc08"])


if __name__ == "__main__":
    unittest.main()
