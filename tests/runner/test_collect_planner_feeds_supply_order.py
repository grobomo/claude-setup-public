"""#4570: src_delegate returns user keys, then supply-fix keys, then the
rest, each group in delegate.jsonl order; p0_step.pick takes the supply
key before the older plain key.
Run: python3 -I tests/runner/test_collect_planner_feeds_supply_order.py"""
import json
import os
import tempfile
import time
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
RUN = os.path.join(HERE, "..", "..", "modules", "runner")
FEEDS = os.path.join(RUN, "collect-planner-feeds")

ROWS = [
    {"key": "dl-plain1", "text": "Plan: tidy a wiki page"},
    {"key": "dl-supply", "text": "Plan: fix start-planner-run feed order"},
    {"key": "dl-user00", "text": "Plan: user ask", "priority": "user"},
    {"key": "dl-plain2", "text": "Plan: another plain"},
    {"key": "dl-supply2", "text": "p0-support: more supply"},
]


def load():
    m = SourceFileLoader("cpf2", FEEDS).load_module()
    m.built_keys = lambda: set()
    m.posted_keys = lambda: {}
    return m


class T(unittest.TestCase):
    def tmp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        return t.name

    def feed(self):
        d = self.tmp()
        with open(os.path.join(d, "delegate.jsonl"), "w") as f:
            for r in ROWS:
                f.write(json.dumps(r) + "\n")
        return d

    def test_order(self):
        m = load()
        keys = [r["key"] for r in m.src_delegate(self.feed())]
        self.assertEqual(keys, ["dl-user00", "dl-supply", "dl-supply2",
                                "dl-plain1", "dl-plain2"])

    def test_pick_takes_supply_before_plain(self):
        import sys
        sys.path.insert(0, RUN)
        import p0_step
        m = load()
        d = self.tmp()
        feed = os.path.join(d, "feed.jsonl")
        rows = [r for r in m.src_delegate(self.feed())
                if r["key"] != "dl-user00"]
        with open(feed, "w") as f:
            for r in rows:
                f.write(json.dumps(r) + "\n")
        got = p0_step.pick(["w1"], feed, os.path.join(d, "claims.jsonl"),
                           os.path.join(d, "ticks.jsonl"), 3600,
                           time.time(), write=False)
        self.assertEqual(got[0], "dl-supply")


if __name__ == "__main__":
    unittest.main()
