#!/usr/bin/env python3
"""spot_check.py (#3188). usage: python3 -I tests/pain/test_spot_check.py"""
import importlib.util, os, random, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("SPOT_CHECK_PY") or os.path.join(
    HERE, "..", "..", "modules", "pain", "scorer", "spot_check.py")
spec = importlib.util.spec_from_file_location("spot_check", TOOL)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

END = "2026-12-21T00:00:00Z"


def card(num, day, size):
    return {"number": num, "size": size,
            "merged_at": "2026-12-%02dT12:00:00Z" % day}


# 10 cards in the week, sizes 1..10; numbers 1..10
WEEK = [card(i, 14 + i % 6, i) for i in range(1, 11)]
LATE = card(99, 22, 5)  # merged after the week


class Pick(unittest.TestCase):
    def test_n_distinct(self):
        got = mod.pick(WEEK, END, 5, random.Random(1))
        nums = [c["number"] for c in got]
        self.assertEqual(len(nums), 5)
        self.assertEqual(len(set(nums)), 5)

    def test_both_halves(self):
        for seed in range(50):
            got = mod.pick(WEEK, END, 5, random.Random(seed))
            sizes = [c["size"] for c in got]
            self.assertTrue(any(s <= 5 for s in sizes), sizes)
            self.assertTrue(any(s > 5 for s in sizes), sizes)

    def test_after_week_never_picked(self):
        cards = WEEK[:4] + [LATE]
        got = mod.pick(cards, END, 5, random.Random(0))
        self.assertNotIn(99, [c["number"] for c in got])
        for seed in range(50):
            got = mod.pick(WEEK + [LATE], END, 9, random.Random(seed))
            self.assertNotIn(99, [c["number"] for c in got])

    def test_at_week_end_excluded(self):
        c = {"number": 7, "size": 1, "merged_at": END}
        self.assertEqual(mod.pick([c], END, 5, random.Random(0)), [])

    def test_unmerged_skipped(self):
        c = {"number": 8, "size": 1, "merged_at": None}
        self.assertEqual(mod.pick([c], END, 5, random.Random(0)), [])

    def test_seeded_same_twice(self):
        a = mod.pick(WEEK, END, 5, random.Random(42))
        b = mod.pick(WEEK, END, 5, random.Random(42))
        self.assertEqual(a, b)

    def test_fewer_than_n_returns_all(self):
        got = mod.pick(WEEK[:3] + [LATE], END, 5, random.Random(0))
        self.assertEqual(sorted(c["number"] for c in got), [1, 2, 3])

    def test_default_rng(self):
        self.assertEqual(len(mod.pick(WEEK, END)), 5)


if __name__ == "__main__":
    unittest.main()
