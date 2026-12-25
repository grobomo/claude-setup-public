#!/usr/bin/env python3
"""predict.py (#3102). usage: python3 -I tests/pain/test_pain_predict.py"""
import json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
PRED = os.environ.get("PREDICT_PY") or os.path.join(ROOT, "modules", "pain", "predict.py")
CAT = {"predict": {"merged_prs": {"floor": 1, "spread_lo": 0.5, "spread_hi": 10}}}


class Predict(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.out = os.path.join(self.t, "calls")
        stub = os.path.join(self.t, "ml")
        with open(stub, "w") as f:
            f.write('#!/bin/sh\nprintf "%%s|" "$@" >> %s\necho >> %s\n' % (self.out, self.out))
        os.chmod(stub, 0o755)
        self.stub = stub

    def cat(self, c):
        p = os.path.join(self.t, "cat.json")
        json.dump(c, open(p, "w"))
        return p

    def run_p(self, series, day, cat=CAT):
        s = os.path.join(self.t, "s.json")
        json.dump(series, open(s, "w"))
        env = dict(os.environ, MASTER_LOG_CMD=self.stub, PAIN_CATALOG=self.cat(cat))
        return subprocess.run([sys.executable, "-I", PRED, "--signal", "merged_prs",
                               "--series", s, "--day", day],
                              env=env, capture_output=True, text=True)

    def lines(self):
        return open(self.out).read().splitlines() if os.path.exists(self.out) else []

    def days(self, vals, start=1):
        return [{"day": "2026-12-%02d" % (start + i), "actual": v} for i, v in enumerate(vals)]

    def test_two_day_hand_value(self):
        # level 2; then 4: level .3*4+.7*2=2.6, trend .1*.6=.06 -> 2.66
        r = self.run_p(self.days([2, 4]), "2026-12-03")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("expected=2.6600", r.stdout)

    def test_ten_day_ramp_hand_value(self):
        lv, tr = 1.0, 0.0
        for a in range(2, 11):
            nl = 0.3 * a + 0.7 * (lv + tr)
            tr = 0.1 * (nl - lv) + 0.9 * tr
            lv = nl
        r = self.run_p(self.days(range(1, 11)), "2026-12-11")
        self.assertIn("expected=%.4f" % (lv + tr), r.stdout)
        self.assertEqual(len(self.lines()), 1)
        self.assertTrue(self.lines()[0].startswith("add|pain|predict.merged_prs|1|2026-12-11|"))

    def test_day_itself_ignored(self):
        a = self.run_p(self.days(range(1, 6)), "2026-12-06").stdout
        b = self.run_p(self.days(range(1, 6)) + [{"day": "2026-12-06", "actual": 99}],
                       "2026-12-06").stdout
        c = self.run_p(self.days(range(1, 6)) + [{"day": "2026-12-07", "actual": 99}],
                       "2026-12-06").stdout
        self.assertEqual(a, b)
        self.assertEqual(a, c)

    def test_gap_is_absent_not_zero(self):
        gap = [{"day": "2026-12-01", "actual": 5}, {"day": "2026-12-03", "actual": 5}]
        a = self.run_p(gap, "2026-12-04").stdout.split()[1]
        self.assertEqual(a, self.run_p(self.days([5, 5]), "2026-12-04").stdout.split()[1])
        self.assertNotEqual(a, self.run_p(self.days([5, 0, 5]), "2026-12-04").stdout.split()[1])

    def test_null_actual_is_absent(self):
        a = self.run_p(self.days([5, None, 5]), "2026-12-04").stdout.split()[1]
        self.assertEqual(a, self.run_p(self.days([5, 5]), "2026-12-04").stdout.split()[1])

    def test_floor_applies_on_cold_start(self):
        self.assertIn("expected=1.0000", self.run_p([], "2026-12-04").stdout)

    def test_no_floor_exit_2_no_line(self):
        r = self.run_p(self.days([3, 3]), "2026-12-03",
                       {"predict": {"merged_prs": {"spread_lo": 1, "spread_hi": 2}}})
        self.assertEqual(r.returncode, 2)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1)
        self.assertEqual(self.lines(), [])

    def test_real_catalog_has_floor_and_rule(self):
        c = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))
        self.assertEqual(c["predict"]["merged_prs"], {"floor": 1, "spread_lo": 0.5, "spread_hi": 10})
        rules = json.load(open(os.path.join(ROOT, "modules", "pain", "master-log-rules", "pain.json")))
        mine = [r for r in rules["rules"] if r["kind"] == "predict.merged_prs"]
        self.assertEqual([r["level"] for r in mine], [0])  # writer sends 1, rule drops to 0


if __name__ == "__main__":
    unittest.main()
