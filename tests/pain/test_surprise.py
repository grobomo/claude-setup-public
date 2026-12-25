#!/usr/bin/env python3
"""Surprise value (#3087). usage: python3 -I tests/pain/test_surprise.py"""
import os, sys, unittest
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "..", "modules", "pain"))
import surprise as S


class T(unittest.TestCase):
    def test_cold_start(self):
        self.assertIsNone(S.surprise(9, 5, 5, 1.0, 6))
        self.assertIsNotNone(S.surprise(9, 5, 5, 1.0, 7))

    def test_bar_is_lower_of_two(self):
        # Card formula: min(Holt, median). Holt above median -> median is the bar.
        holt, med, actual = 8.0, 6.0, 9.0
        self.assertEqual(S.surprise(actual, holt, med, 1.0, 10), 3.0)
        self.assertEqual(S.surprise(actual, holt, holt, 1.0, 10), 1.0)

    def test_dip_then_spike_scripted(self):
        # Holt chases a dip (2); median stays 6. min() picks Holt, so the
        # spike scores the same as Holt alone (see PR: card says "lower").
        self.assertEqual(S.surprise(8, 2.0, 6.0, 1.0, 10),
                         S.surprise(8, 2.0, 2.0, 1.0, 10))

    def test_uses_lower_of_two(self):
        self.assertEqual(S.surprise(10, 4, 8, 2.0, 9), 3.0)
        self.assertEqual(S.surprise(10, 8, 4, 2.0, 9), 3.0)

    def test_spread_bounded(self):
        s = 1.0
        for e in [100, -100, 0, 0, 1000] + [0] * 50:
            s = S.spread_update(s, e, 0.5, 3.0)
            self.assertTrue(0.5 <= s <= 3.0)
        self.assertEqual(S.spread_update(1.0, 1000, 0.5, 3.0), 3.0)
        self.assertEqual(S.spread_update(0.5, 0, 0.5, 3.0), 0.5)

    def test_flag_over_cap(self):
        self.assertTrue(S.is_suspect(5.1, 5))
        self.assertFalse(S.is_suspect(5, 5))
        self.assertFalse(S.is_suspect(None, 5))
        self.assertIn("check the input", S.format_with_raw(9, 6.0, "merged", 5))

    def test_format_raw_first(self):
        self.assertEqual(S.format_with_raw(7, 1.4, "merged"), "merged 7 (+1.4)")
        self.assertEqual(S.format_with_raw(7, -0.5, "merged"), "merged 7 (-0.5)")
        self.assertEqual(S.format_with_raw(7, None, "merged"), "merged 7")
        self.assertTrue(S.format_with_raw(7, 1.4).startswith("7"))

    def test_zero_spread_refused(self):
        with self.assertRaises(ValueError):
            S.surprise(1, 1, 1, 0, 9)


if __name__ == "__main__":
    unittest.main()
