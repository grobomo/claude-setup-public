#!/usr/bin/env python3
"""below_floor.py (#3154). usage: python3 -I tests/pain/test_below_floor.py"""
import json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
TOOL = os.environ.get("BELOW_FLOOR_PY") or os.path.join(ROOT, "modules", "pain", "below_floor.py")
CAT = {"predict": {"merged_prs": {"floor": 1, "spread_lo": 0.5, "spread_hi": 10}}}


class BelowFloor(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)

    def run_t(self, rows, day, cat=CAT):
        s, c = os.path.join(self.t, "s.json"), os.path.join(self.t, "c.json")
        json.dump(rows, open(s, "w"))
        json.dump(cat, open(c, "w"))
        return subprocess.run([sys.executable, "-I", TOOL, "--signal", "merged_prs",
                               "--series", s, "--day", day],
                              env=dict(os.environ, PAIN_CATALOG=c), capture_output=True, text=True)

    def rows(self, vals, start=1):
        return [{"day": "2026-12-%02d" % (start + i), "actual": v} for i, v in enumerate(vals)]

    def test_three_days_at_or_under(self):
        r = self.run_t(self.rows([5, 4, 1, 0, 1]), "2026-12-05")
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "below floor for 3 days"))

    def test_day_above_resets(self):
        r = self.run_t(self.rows([0, 0, 3, 1]), "2026-12-04")
        self.assertEqual(r.stdout.strip(), "below floor for 1 day")

    def test_above_on_last_day_is_zero(self):
        r = self.run_t(self.rows([0, 0, 3]), "2026-12-03")
        self.assertEqual(r.stdout.strip(), "below floor for 0 days")

    def test_missing_day_not_counted(self):
        rows = self.rows([0, 0, 0, 0])
        del rows[1]  # 12-02 absent
        self.assertEqual(self.run_t(rows, "2026-12-04").stdout.strip(), "below floor for 2 days")
        rows = self.rows([0, None, 0])  # null = absent
        self.assertEqual(self.run_t(rows, "2026-12-03").stdout.strip(), "below floor for 1 day")

    def test_missing_today_is_zero(self):
        r = self.run_t(self.rows([0, 0]), "2026-12-03")
        self.assertEqual(r.stdout.strip(), "below floor for 0 days")

    def test_month_boundary(self):
        rows = [{"day": "2026-11-30", "actual": 0}, {"day": "2026-12-01", "actual": 1}]
        self.assertEqual(self.run_t(rows, "2026-12-01").stdout.strip(), "below floor for 2 days")

    def test_missing_floor_exits_2(self):
        for cat in ({"predict": {}}, {}, {"predict": {"merged_prs": {"spread_lo": 1}}}):
            r = self.run_t(self.rows([0]), "2026-12-01", cat)
            self.assertEqual((r.returncode, r.stdout), (2, ""))
            self.assertIn("no floor", r.stderr)

    def test_real_catalog_has_floor(self):
        s = os.path.join(self.t, "s.json")
        json.dump(self.rows([1]), open(s, "w"))
        env = {k: v for k, v in os.environ.items() if k != "PAIN_CATALOG"}
        r = subprocess.run([sys.executable, "-I", TOOL, "--signal", "merged_prs", "--series", s,
                            "--day", "2026-12-01"], env=env, capture_output=True, text=True)
        self.assertEqual(r.stdout.strip(), "below floor for 1 day")


if __name__ == "__main__":
    unittest.main()
