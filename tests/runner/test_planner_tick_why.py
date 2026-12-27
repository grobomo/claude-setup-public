"""Test (#3365): the draft cap is 1500 s and a draft timeout is
named in the tick row. Run: python3 -I tests/runner/test_planner_tick_why.py"""
import importlib.machinery
import importlib.util
import json
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "modules", "runner",
                   "start-planner-run")


def load():
    ld = importlib.machinery.SourceFileLoader("spr", SRC)
    spec = importlib.util.spec_from_loader("spr", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


class T(unittest.TestCase):
    def test_cap(self):
        self.assertEqual(load().DRAFT_TIMEOUT_S, 1500)

    def test_timeout_row(self):
        m = load()
        m.DRAFT_TIMEOUT_S = 1
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        cards = [{"number": 1, "state": "OPEN", "status": "Queued",
                  "labels": [], "title": "x"}]
        cf = os.path.join(d, "cards.json")
        json.dump(cards, open(cf, "w"))
        os.environ.update(
            PLANNER_CARDS_CMD="cat " + cf,
            PLANNER_ROUTER_STATE=os.path.join(d, "none"),
            PLANNER_FEEDS_CMD="true", PLANNER_COMMENTS_CMD="true",
            PLANNER_DRAFT_CMD="sleep 5")
        m.startable = lambda c, p, t=(): [1]
        m.router_state = lambda: (set(), (3, 3), "t")
        m.need_items = lambda *a: 1
        m.write_feed = lambda p, c, p0, n: open(p, "w").write("f") and {}
        m.WINDOW_S = 0
        with self.assertRaises(m.subprocess.TimeoutExpired):
            m.tick(1728, d, False)
        rows = [json.loads(x) for x in
                open(os.path.join(d, "planner-ticks.jsonl"))]
        self.assertTrue(rows[-1]["why"].startswith("draft timed out after"),
                        rows)


if __name__ == "__main__":
    unittest.main()
