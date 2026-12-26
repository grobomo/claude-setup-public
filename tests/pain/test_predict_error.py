#!/usr/bin/env python3
"""Prediction error / MASE (#3104).
usage: python3 -I tests/pain/test_predict_error.py"""
import math, os, sys, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain", "scorer"))
import predict_error as P  # noqa: E402


def ser(vals):
    return [{"day": d, "actual": v} for d, v in vals.items()]


def pred(vals):
    return [{"day": d, "expected": v} for d, v in vals.items()]


class T(unittest.TestCase):
    def test_hand_worked_5_days(self):
        # actual 10 12 11 15 14; expected days 2-5: 11 12 14 14
        # err 1 1 1 0 -> 0.75; naive_err 2 1 4 1 -> 2.0
        s = ser({1: 10, 2: 12, 3: 11, 4: 15, 5: 14})
        rows = P.score(s, pred({2: 11, 3: 12, 4: 14, 5: 14}))
        self.assertEqual([r["naive"] for r in rows], [10, 12, 11, 15])
        self.assertAlmostEqual(P.mase(rows, 30), 0.375)
        # window 2: err (1+0)/2, naive_err (4+1)/2 -> 0.2
        self.assertAlmostEqual(P.mase(rows, 2), 0.2)

    def test_iso_dates(self):
        s = ser({"2026-12-31": 3, "2027-01-01": 5})
        rows = P.score(s, pred({"2027-01-01": 4}))
        self.assertEqual(rows[0]["naive"], 3)

    def test_model_equal_naive_is_one(self):
        s = ser({1: 3, 2: 7, 3: 2, 4: 9})
        rows = P.score(s, pred({2: 3, 3: 7, 4: 2}))
        self.assertAlmostEqual(P.mase(rows, 10), 1.0)

    def test_gap_day_no_naive(self):
        s = ser({1: 5, 3: 6, 4: 8})  # day 2 absent, not zero
        rows = P.score(s, pred({3: 6, 4: 7}))
        by = {r["day"]: r for r in rows}
        self.assertIsNone(by[3]["naive"])
        self.assertIsNone(by[3]["naive_err"])
        self.assertEqual(by[4]["naive"], 6)
        self.assertAlmostEqual(P.mase(rows, 10), 0.5)

    def test_no_actual_no_row(self):
        rows = P.score(ser({1: 5}), pred({2: 5}))
        self.assertEqual(rows, [])
        self.assertIsNone(P.mase(rows, 10))

    def test_flat_series_finite(self):
        s = ser({1: 4, 2: 4, 3: 4})
        rows = P.score(s, pred({2: 4, 3: 5}))
        m = P.mase(rows, 10)
        self.assertTrue(math.isfinite(m))
        self.assertAlmostEqual(P.mase(rows, 10, floor=1.0), 0.5)

    def test_weekly_pattern_week_baseline_beats_yesterday(self):
        # period-7 series: weekdays 10, weekend 2; model is exact
        v = [10, 10, 10, 10, 10, 2, 2] * 3
        s = ser({d + 1: x for d, x in enumerate(v)})
        rows = P.score(s, pred({d + 1: x for d, x in enumerate(v) if d >= 7}))
        self.assertTrue(all(r["week_err"] == 0 for r in rows))
        self.assertEqual(P.mase(rows, 30, base="week"), 0.0)
        self.assertLess(sum(r["week_err"] for r in rows),
                        sum(r["naive_err"] for r in rows))

    def test_week_gap_is_none_not_zero(self):
        rows = P.score(ser({1: 5, 8: 6}), pred({8: 6}))
        self.assertEqual(rows[0]["week"], 5)
        rows = P.score(ser({2: 5, 8: 6}), pred({8: 6}))
        self.assertIsNone(rows[0]["week"])
        self.assertIsNone(P.mase(rows, 5, base="week"))

    def test_iso_week(self):
        rows = P.score(ser({"2026-12-18": 3, "2026-12-25": 5}),
                       pred({"2026-12-25": 4}))
        self.assertEqual(rows[0]["week"], 3)


if __name__ == "__main__":
    unittest.main()
