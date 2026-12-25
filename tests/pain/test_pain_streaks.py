#!/usr/bin/env python3
"""Pain readings keep clean_runs and last_pain_at (#3079).
usage: python3 -I tests/pain/test_pain_streaks.py
"""
import os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain"))
import rewards


class Streaks(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.tmp.cleanup()

    def w(self, value, at, **kw):
        return rewards.write_reading("s", value, 10, "u", checked_at=at,
                                     directory=self.tmp.name, now=at, **kw)

    def test_three_fresh_positive(self):
        for i in range(3):
            r = self.w(20, 1000 + i)
        self.assertEqual(r["clean_runs"], 3)
        self.assertIsNone(r["last_pain_at"])
        self.assertEqual(rewards.read_reading("s", self.tmp.name)["clean_runs"], 3)

    def test_zero_margin_resets_and_stamps(self):
        for i in range(3):
            self.w(20, 1000 + i)
        r = self.w(10, 2000)
        self.assertEqual((r["clean_runs"], r["last_pain_at"]), (0, 2000))
        r = self.w(20, 2001)
        self.assertEqual((r["clean_runs"], r["last_pain_at"]), (1, 2000))

    def test_stale_resets_not_adds(self):
        self.w(5, 900)
        self.w(20, 1000); self.w(20, 1001)
        r = self.w(20, 1002, stale=True)
        self.assertEqual((r["clean_runs"], r["last_pain_at"]), (0, 900))
        self.w(20, 1003)
        r = rewards.write_reading("s", 20, 10, "u", checked_at=1003,
                                  directory=self.tmp.name, now=1003 + 5000)
        self.assertEqual(r["clean_runs"], 0)

    def test_stale_pain_reading_does_not_stamp(self):
        r = self.w(1, 1000, stale=True)
        self.assertEqual((r["clean_runs"], r["last_pain_at"]), (0, None))


if __name__ == "__main__":
    unittest.main()
