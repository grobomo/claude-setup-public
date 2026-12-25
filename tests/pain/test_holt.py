#!/usr/bin/env python3
"""Holt expected level (#3086). usage: python3 -I tests/pain/test_holt.py"""
import os, sys, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain"))
import holt


def run(series):
    s = None
    for a in series:
        s = holt.step(s, a)
    return s


class Holt(unittest.TestCase):
    def test_first_actual_sets_level(self):
        self.assertEqual(holt.step(None, 7), {"level": 7.0, "trend": 0.0})

    def test_cold_expected_is_floor(self):
        self.assertEqual(holt.expected(None, 3), 3)

    def test_rising_series_rises(self):
        s, prev = None, None
        for a in range(10, 30, 2):
            s = holt.step(s, a)
            e = holt.expected(s, 0)
            if prev is not None:
                self.assertGreater(e, prev)
            prev = e
        self.assertGreater(prev, 20)

    def test_gap_leaves_state(self):
        s = run([5, 6, 8])
        self.assertEqual(holt.step(s, None), s)
        self.assertIsNot(holt.step(s, None), s)
        self.assertIsNone(holt.step(None, None))
        self.assertEqual(run([5, 6, 8, None, None]), s)

    def test_floor_wins(self):
        s = run([1, 1, 1])
        self.assertEqual(holt.expected(s, 4), 4)
        self.assertEqual(holt.expected(run([9, 9, 9]), 4), 9)

    def test_no_lookahead(self):
        # expected for a day comes from the state before it
        s = run([10, 12, 14])
        e = holt.expected(s, 0)
        for actual in (0, 14, 1000):
            self.assertEqual(holt.expected(s, 0), e)
            after = holt.step(s, actual)
            self.assertNotEqual(after["level"], float(actual))
        # smoothing, not copying: 10 -> actual 20 gives 0.3*20+0.7*10
        self.assertAlmostEqual(holt.step({"level": 10.0, "trend": 0.0}, 20)["level"], 13.0)

    def test_no_rewards_import(self):
        with open(os.path.join(HERE, "..", "..", "modules", "pain", "holt.py")) as f:
            self.assertNotIn("rewards", [l.split()[1] for l in f if l.startswith(("import ", "from "))])


if __name__ == "__main__":
    unittest.main()
