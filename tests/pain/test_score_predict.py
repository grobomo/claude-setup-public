#!/usr/bin/env python3
"""score_predict.py (#3125). usage: python3 -I tests/pain/test_score_predict.py"""
import json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SP = os.environ.get("SCORE_PREDICT_PY") or os.path.join(ROOT, "modules", "pain", "scorer", "score_predict.py")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import predict_error  # noqa: E402

D = lambda n: "2026-12-%02d" % n
ACT = [10, 12, 11, 15, 14]          # days 1-5
EXP = {2: 11, 3: 12, 4: 14, 5: 14}  # same numbers as test_predict_error: mase 0.375


class Score(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.out = os.path.join(self.t, "calls")
        stub = os.path.join(self.t, "ml")
        with open(stub, "w") as f:
            f.write('#!/bin/sh\nprintf "%%s|" "$@" >> %s\necho >> %s\n' % (self.out, self.out))
        os.chmod(stub, 0o755)
        self.stub = stub
        self.log = []

    def pred(self, n, e, kind="predict.merged_prs"):
        self.log.append({"part": "pain", "kind": kind, "level": 1, "subject": D(n),
                         "msg": "day=%s expected=%.4f floor=1 spread=1.0000" % (D(n), e)})

    def run_s(self, day, actual=ACT, extra=()):
        with open(os.path.join(self.t, "master.jsonl"), "w") as f:
            for e in self.log:
                f.write(json.dumps(e) + "\n")
            f.write("not json\n")
        s = os.path.join(self.t, "s.json")
        json.dump([{"day": D(i + 1), "actual": v} for i, v in enumerate(actual)], open(s, "w"))
        env = dict(os.environ, MASTER_LOG_CMD=self.stub, MASTER_LOG_DIR=self.t)
        return subprocess.run([sys.executable, "-I", SP, "--series", s, "--day", D(day)] + list(extra),
                              env=env, capture_output=True, text=True)

    def lines(self):
        return open(self.out).read().splitlines() if os.path.exists(self.out) else []

    def test_one_line_with_mase_value(self):
        for n, e in EXP.items():
            self.pred(n, e)
        r = self.run_s(5)
        self.assertEqual(r.returncode, 0, r.stderr)
        want = predict_error.mase(predict_error.score(
            [{"day": D(i + 1), "actual": v} for i, v in enumerate(ACT)],
            [{"day": D(n), "expected": e} for n, e in EXP.items()]), 30)
        self.assertAlmostEqual(want, 0.375)
        self.assertEqual(len(self.lines()), 1)
        self.assertTrue(self.lines()[0].startswith("add|pain|score.merged_prs|1|%s|" % D(5)))
        self.assertIn("mase=0.3750", self.lines()[0])

    def test_later_predict_line_for_a_day_is_ignored(self):
        for n, e in EXP.items():
            self.pred(n, e)
        self.pred(4, 15)  # appended after the first line dated day 4
        self.pred(5, 99)
        r = self.run_s(5)
        self.assertIn("mase=0.3750", r.stdout)

    def test_backdated_predict_line_is_not_scored(self):
        self.pred(4, 99)  # day 4 line written on day 9: skipped
        self.log[-1]["ts"] = D(9) + "T08:00:00Z"
        for n, e in EXP.items():
            self.pred(n, e)
        r = self.run_s(5)
        self.assertIn("mase=0.3750", r.stdout)

    def test_week_mase_on_line_when_a_week_back_exists(self):
        act = [10, 12, 11, 15, 14, 9, 8, 10, 13]  # days 1-9
        for n, e in {8: 10, 9: 13}.items():
            self.pred(n, e)
        r = self.run_s(9, actual=act)
        self.assertEqual(r.returncode, 0, r.stderr)
        # day 8 vs day 1: err 0, week_err 0; day 9 vs day 2: 0, 1 -> 0.0
        self.assertIn("week_mase=0.0000", self.lines()[0])
        self.assertIn("mase=0.0000 window", self.lines()[0])

    def test_weekday_pattern_baseline_beats_holt_flat_does_not(self):
        wk = [5, 5, 5, 5, 5, 20, 20]
        act = wk * 2  # days 1-14
        for n in (8, 9, 10, 11, 12, 13, 14):  # Holt smooths: always 10
            self.pred(n, 10)
        m = self.run_s(14, actual=act).stdout
        self.assertIn("holt_mae=6.4286 week_mae=0.0000", m)
        self.log = []
        self.out_reset()
        for n in (8, 9, 10, 11, 12, 13, 14):
            self.pred(n, 7)
        m = self.run_s(14, actual=[7] * 14).stdout
        self.assertIn("holt_mae=0.0000 week_mae=0.0000", m)

    def out_reset(self):
        if os.path.exists(self.out):
            os.remove(self.out)

    def test_no_week_mase_without_a_week_back(self):
        for n, e in EXP.items():
            self.pred(n, e)
        self.run_s(5)
        self.assertNotIn("week_mase", self.lines()[0])

    def test_window(self):
        for n, e in EXP.items():
            self.pred(n, e)
        self.assertIn("mase=0.2000", self.run_s(5, extra=["--window", "2"]).stdout)

    def test_missing_actual_day_not_zero(self):
        for n, e in EXP.items():
            self.pred(n, e)
        r = self.run_s(5, actual=[10, 12, 11, 15, None])
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("days=3", r.stdout)

    def test_future_days_not_scored(self):
        for n, e in EXP.items():
            self.pred(n, e)
        self.assertIn("days=2", self.run_s(3).stdout)

    def test_already_scored_day_writes_nothing(self):
        for n, e in EXP.items():
            self.pred(n, e)
        self.log.append({"part": "pain", "kind": "score.merged_prs", "subject": D(5), "msg": ""})
        r = self.run_s(5)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.lines(), [])

    def test_no_predictions_exit_3_no_line(self):
        r = self.run_s(5)
        self.assertEqual(r.returncode, 3)
        self.assertEqual(self.lines(), [])

    def test_other_kind_ignored(self):
        self.pred(3, 12, "predict.other")
        self.assertEqual(self.run_s(5).returncode, 3)

    def test_rule_gives_kind_level_0_and_no_rewards_import(self):
        rules = json.load(open(os.path.join(ROOT, "modules", "pain", "master-log-rules", "pain.json")))
        self.assertIn(0, [r["level"] for r in rules["rules"] if r["kind"] == "score.merged_prs"])
        self.assertNotIn("import rewards", open(SP).read())


if __name__ == "__main__":
    unittest.main()
