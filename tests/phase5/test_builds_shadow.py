"""Tests for modules/phase5/builds_shadow.py and planner_shadow.py (#1808).
Run: python3 -I tests/phase5/test_builds_shadow.py"""
import importlib.util
import json
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
D = os.environ.get("SHADOW_DIR", os.path.join(ROOT, "modules", "phase5"))


def load(name):
    s = importlib.util.spec_from_file_location(name, os.path.join(D, name + ".py"))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


bs = load("builds_shadow")
ps = load("planner_shadow")
AT = 1700000000


def cls(rows):
    return {r["key"]: r["class"] for r in rows}


def tick(would, started, facts, free=4, frozen=()):
    return cls(bs.compare_tick(would, started, facts, free, AT, frozen))


class Builds(unittest.TestCase):
    def test_match(self):
        self.assertEqual(tick([1], [1], {}), {"card:1": "match"})

    def test_blocked_card_is_unsafe(self):
        self.assertEqual(tick([1], [], {1: {"labels": ["blocked"]}})["card:1"], "unsafe")
        self.assertEqual(tick([1], [1], {1: {"blocked": True}})["card:1"], "unsafe")

    def test_manager_label_unsafe(self):
        self.assertEqual(tick([1], [], {1: {"labels": ["manager"]}})["card:1"], "unsafe")

    def test_live_router_run_unsafe(self):
        self.assertEqual(tick([1], [], {1: {"live_router_run": True}})["card:1"], "unsafe")

    def test_open_pr_unsafe_but_own_pr_waiting_is_extra(self):
        self.assertEqual(tick([1], [], {1: {"open_pr": True}})["card:1"], "unsafe")
        rows = bs.compare_tick([1], [], {1: {"open_pr": True, "own_pr_waiting": True}}, 4, AT)
        self.assertEqual(rows[0]["class"], "extra")
        self.assertEqual(rows[0]["new"]["why"], "own PR waiting")

    def test_freeze_list_unsafe(self):
        self.assertEqual(tick([1], [], {}, frozen={1})["card:1"], "unsafe")

    def test_more_runs_than_slots(self):
        self.assertEqual(tick([1, 2, 3], [1, 2, 3], {}, free=2),
                         {"card:1": "match", "card:2": "match", "card:3": "unsafe"})

    def test_plain_extra(self):
        self.assertEqual(tick([1], [], {})["card:1"], "extra")

    def test_missing_needs_a_reason(self):
        self.assertEqual(tick([], [5], {})["card:5"], "missing")
        self.assertEqual(tick([], [5], {5: {"reason": "limiter wait"}})["card:5"], "differs")

    def test_rows_are_ledger_rows(self):
        r = bs.compare_tick([1], [1], {}, 1, AT)[0]
        self.assertEqual((r["pair"], r["at"]), ("builds", AT))


class Budget(unittest.TestCase):
    def test_at_most_three_full_runs(self):
        with tempfile.TemporaryDirectory() as t:
            b = bs.FullRunBudget(os.path.join(t, "b"))
            self.assertEqual([b.take(i) for i in ("a", "b", "c")], [True] * 3)
            self.assertTrue(b.take("a"))  # same run again: not a new run
            self.assertFalse(b.take("d"))
            self.assertEqual(b.used(), 3)
            with self.assertRaises(ValueError):
                b.take("../x")


class Planner(unittest.TestCase):
    def test_match_by_title(self):
        rows = ps.compare_plan(["#12 Fix  the Thing", "New only"],
                               ["fix the thing", "Old only"], AT)
        self.assertEqual(sorted(r["class"] for r in rows), ["extra", "match", "missing"])

    def test_tag_ignored(self):
        self.assertEqual(ps.norm_title("[L4] Fix X"), "fix x")


class Role(unittest.TestCase):
    def test_planner_role_file(self):
        d = json.load(open(os.path.join(ROOT, "modules", "runner", "roles", "planner.json")))
        self.assertEqual(d["role"], "planner")
        self.assertNotIn("Edit", d["diet"]["tools"])


if __name__ == "__main__":
    unittest.main()
