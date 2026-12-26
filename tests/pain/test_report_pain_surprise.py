#!/usr/bin/env python3
"""report-pain-surprise: raw count first, then surprise (#3151).
usage: python3 -I tests/pain/test_report_pain_surprise.py
"""
import datetime, json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "report-pain-surprise")
DAY = "2026-12-20"


def day(n):
    d = datetime.date.fromisoformat(DAY) + datetime.timedelta(days=n)
    return d.isoformat()


class Report(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = self.tmp.name
        self.lines, self.card = [], 0
        cat = os.path.join(self.d, "catalog.json")
        with open(cat, "w") as f:
            json.dump({"predict": {"merged_prs": {
                "floor": 1, "spread_lo": 0.5, "spread_hi": 10}}}, f)
        self.cat = cat

    def tearDown(self):
        self.tmp.cleanup()

    def merged(self, n, count):
        for _ in range(count):
            self.card += 1
            self.lines.append({"ts": day(n) + "T10:00:00Z", "part": "pain",
                               "kind": "good.card.merged",
                               "subject": str(self.card)})

    def predict(self, exp, spread, at=0):
        self.lines.append({"ts": day(at) + "T00:05:00Z", "part": "pain",
                           "kind": "predict.merged_prs", "subject": DAY,
                           "msg": "day=%s expected=%.4f floor=1 spread=%.4f"
                           % (DAY, exp, spread)})

    def run_tool(self):
        with open(os.path.join(self.d, "master.jsonl"), "w") as f:
            for l in self.lines:
                f.write(json.dumps(l) + "\n")
        env = dict(os.environ, MASTER_LOG_DIR=self.d, PAIN_CATALOG=self.cat)
        p = subprocess.run([sys.executable, "-I", TOOL, "--day", DAY],
                           env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        return p.stdout.splitlines()

    def history(self, days, per_day=4):
        for n in range(-days, 0):
            self.merged(n, per_day)

    def test_raw_then_surprise(self):
        self.history(7)          # median 4
        self.predict(3.0, 2.0)   # bar = max(3, 4) = 4
        self.merged(0, 7)        # (7 - 4) / 2 = +1.5
        self.assertEqual(self.run_tool(), ["merged 7 (+1.5)"])

    def test_under_7_days_raw_only(self):
        self.history(6)
        self.predict(3.0, 2.0)
        self.merged(0, 7)
        self.assertEqual(self.run_tool(), ["merged 7"])

    def test_below_floor_days(self):
        for n in range(-7, -2):
            self.merged(n, 4)
        self.merged(-2, 3)       # above the floor: ends the run
        self.merged(-1, 1)       # at the floor
        self.merged(0, 1)
        self.predict(4.0, 2.0)   # (1 - 4) / 2 = -1.5
        out = self.run_tool()
        self.assertEqual(out[0], "merged 1 (-1.5)")
        self.assertEqual(out[1], "below floor for 2 days")

    def test_late_predict_line_ignored(self):
        self.history(7)
        self.predict(3.0, 2.0, at=1)   # written the day after: late
        self.merged(0, 7)
        self.assertEqual(self.run_tool(), ["merged 7"])

    def test_first_predict_line_wins(self):
        self.history(7)
        self.predict(3.0, 2.0)
        self.predict(3.0, 0.5)         # a second line the same day
        self.merged(0, 7)
        self.assertEqual(self.run_tool(), ["merged 7 (+1.5)"])

    def test_empty_log(self):
        self.assertEqual(self.run_tool(),
                         ["merged 0", "below floor for 1 days"])


if __name__ == "__main__":
    unittest.main()
