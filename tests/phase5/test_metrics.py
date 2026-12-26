#!/usr/bin/env python3
"""Tests for modules/phase5/metrics.py and tools/phase5-measure (#1804).
Run: python3 -I tests/phase5/test_metrics.py
Env PHASE5_DIR: use a mutated copy of modules/phase5."""
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
MOD = os.environ.get("PHASE5_DIR") or os.path.join(ROOT, "modules", "phase5")
sys.path.insert(0, MOD)
sys.path.insert(0, HERE)
import gen_seed as g  # noqa: E402
import metrics as m  # noqa: E402


class T(unittest.TestCase):
    def test_nearest_rank(self):
        self.assertEqual(m.nearest_rank(list(range(1, 21)), 95), 19)
        self.assertEqual(m.nearest_rank(list(range(1, 101)), 95), 95)
        self.assertEqual(m.nearest_rank([5, 1, 9], 95), 9)
        self.assertEqual(m.nearest_rank([7], 95), 7)
        self.assertEqual(m.nearest_rank(list(range(1, 22)), 95), 20)  # ceil, not floor
        self.assertEqual(m.nearest_rank(list(range(1, 11)), 50), 5)

    def test_known_numbers(self):
        t0 = 1700000000
        w = m.window_metrics(g.day_events(t0), t0, t0 + g.D)
        self.assertEqual(w["reply"]["p95"], 60 * 19)
        self.assertEqual(w["merge"]["p95"], 100 * 19)
        self.assertEqual(w["reply"]["n"], 20)
        self.assertEqual(w["busy"], 1.0)
        self.assertEqual(w["ready_s"], 7200)
        self.assertEqual(w["user_age"], 600)

    def test_busy_ignores_idle_minutes(self):
        t0 = 1700000000
        e = g.day_events(t0)
        # slot x also busy for 5 h with no ready task: ratio unchanged
        e += [g.ev(t0 + 20000, "lease_start", slot="x"), g.ev(t0 + 38000, "lease_end", slot="x")]
        self.assertEqual(m.window_metrics(e, t0, t0 + g.D)["busy"], 1.0)
        # one slot idle during the ready time: 2 of 3 busy
        e = [x for x in g.day_events(t0) if x["data"].get("slot") != "z"]
        self.assertAlmostEqual(m.window_metrics(e, t0, t0 + g.D)["busy"], 2 / 3)

    def test_few_samples_not_a_pass(self):
        r = m.p95_result([10, 20, 30])
        self.assertTrue(r["few"])
        self.assertIsNone(r["p95"])
        self.assertEqual(r["max"], 30)

    def test_clean_run(self):
        e, now = g.three_days()
        days, streak, done = m.clean_days(e, "replies", now)
        self.assertEqual([d[1] for d in days], [True, True, True])
        self.assertTrue(done)

    def test_each_dirty_reason(self):
        for bad, text in (("pain", "pain case"), ("break_glass", "break-glass"), ("flip", "switch flip"),
                          ("watchdog", "watchdog"), ("slow", "metric outside target: reply_p95")):
            e, now = g.three_days(1, bad)
            days, streak, done = m.clean_days(e, "replies", now)
            self.assertEqual([d[1] for d in days], [True, False, True], bad)
            self.assertIn(text, " ".join(days[1][2]), bad)
            self.assertEqual(streak, 1)
            self.assertFalse(done)

    def test_no_data_is_dirty(self):
        """#3308: zero samples for the pair metric is dirty, not clean."""
        for pair, name in (("replies", "reply_p95"), ("review", "merge_p95"), ("builds", "busy")):
            e, now = g.three_days(1, "quiet")
            e.append(g.ev(1700000000, "switch_flip", pair=pair, word="new"))
            days, streak, done = m.clean_days(e, pair, now)
            self.assertEqual([d[1] for d in days], [True, False, True], pair)
            self.assertIn("no data: " + name, days[1][2], pair)
            self.assertNotIn("metric outside target: " + name, days[1][2], pair)
            self.assertFalse(done)

    def test_reset_then_done(self):
        e, _ = g.three_days(0, "break_glass")
        for d in (3, 4, 5):
            e += g.day_events(1700000000 + d * g.D)
        now = 1700000000 + 6 * g.D
        days, streak, done = m.clean_days(e, "replies", now)
        self.assertEqual([d[1] for d in days], [False, True, True, True, True, True])
        self.assertTrue(done)
        # dirty on day 3 resets the count to 0, not to the old streak
        e, _ = g.three_days()
        e += g.day_events(1700000000 + 3 * g.D, "pain")
        days, streak, done = m.clean_days(e, "replies", 1700000000 + 4 * g.D)
        self.assertEqual((streak, done), (0, False))

    def test_other_pair_unaffected(self):
        e, now = g.three_days(1, "break_glass")
        e.append(g.ev(1700000000, "switch_flip", pair="review", word="new"))
        days, _, _ = m.clean_days(e, "review", now)
        self.assertTrue(all(d[1] for d in days))

    def test_pain_owner_outside_pair_is_clean(self):
        """#3303: only a pain case owned by one of the pair's roles counts."""
        t1 = 1700000000 + g.D
        for owner, clean in (("secretary", False), ("tests", True), (None, True)):
            e, now = g.three_days()
            d = {"case": "c"} if owner is None else {"case": "c", "owner": owner}
            e.append({"id": 0, "type": "pain_open", "at": t1 + 100, "agent": "t", "data": d})
            ok, why = m.day_verdict(e, "replies", t1)
            self.assertEqual(ok, clean, (owner, why))

    def test_tool(self):
        e, now = g.three_days(1, "break_glass")
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "ev.jsonl")
            g.write(p, e)
            tool = os.path.join(ROOT, "tools", "phase5-measure")
            r = subprocess.run([tool, "--clean", "replies", "--events", p, "--now", str(now)],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, 1)
            self.assertIn("day 2 (start 1700086400): dirty - break-glass use", r.stdout)
            self.assertIn("1 clean in a row, not done", r.stdout)
            t = subprocess.run([tool, "--targets", "--events", p, "--now", str(1700000000 + g.D)],
                               capture_output=True, text=True)
            self.assertEqual(t.returncode, 0, t.stdout + t.stderr)
            self.assertIn("reply: p95=1140 s (n=20)", t.stdout)
            self.assertIn("busy: 100.0%", t.stdout)
            self.assertIn("oldest user item: 600 s", t.stdout)


if __name__ == "__main__":
    unittest.main()
