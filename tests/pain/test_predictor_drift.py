#!/usr/bin/env python3
"""predictor-drift sensor (#3135, part of #1728).
usage: python3 -I tests/pain/test_predictor_drift.py
Env S = sensor path (tools/run-mutation points it at a mutated copy).
"""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
S = os.environ.get("S") or os.path.join(ROOT, "modules", "pain", "sensors", "predictor-drift")
CAT = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))
LIM = CAT["predictor_drift"]
STUB = "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"$STUB_LOG\"\n"


def day(i):
    return "2026-11-%02d" % (i + 1)


def line(kind, i, msg):
    return json.dumps({"part": "pain", "kind": kind, "subject": day(i), "msg": msg})


class Drift(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = self.tmp.name
        self.stub = os.path.join(self.d, "stub")
        with open(self.stub, "w") as f:
            f.write(STUB)
        os.chmod(self.stub, 0o755)
        self.log = os.path.join(self.d, "raised")

    def tearDown(self):
        self.tmp.cleanup()

    def run_s(self, lines, raise_=True):
        with open(os.path.join(self.d, "master.jsonl"), "w") as f:
            f.write("\n".join(lines) + "\n")
        env = dict(os.environ, MASTER_LOG_DIR=self.d, PAIN_CMD=self.stub, STUB_LOG=self.log,
                   PAIN_RAISE="1" if raise_ else "0")
        r = subprocess.run([sys.executable, S], env=env, capture_output=True, text=True, timeout=30)
        raised = open(self.log).read() if os.path.exists(self.log) else ""
        return r.returncode, raised

    def scored(self, mases):
        return [line("score.merged_prs", i, "day=%s mase=%.4f window=30 days=9" % (day(i), m))
                for i, m in enumerate(mases)]

    def test_limits_sane(self):
        self.assertGreaterEqual(LIM["min_scored"], 14)
        self.assertGreaterEqual(LIM["min_scored"], LIM["days"])

    def test_worse_than_naive_fires(self):
        n, k = LIM["min_scored"], LIM["days"]
        rc, raised = self.run_s(self.scored([0.5] * (n - k) + [LIM["limit"] + 0.5] * k))
        self.assertEqual(rc, 1)
        self.assertIn("--kind predictor_drift", raised)

    def test_plain_run_raises_nothing(self):
        n = LIM["min_scored"]
        rc, raised = self.run_s(self.scored([3.0] * n), raise_=False)
        self.assertEqual((rc, raised), (1, ""))

    def test_quiet_before_min_scored(self):
        rc, raised = self.run_s(self.scored([5.0] * (LIM["min_scored"] - 1)))
        self.assertEqual((rc, raised), (0, ""))

    def test_one_good_day_in_window_is_ok(self):
        n, k = LIM["min_scored"], LIM["days"]
        m = [3.0] * n
        m[n - k] = 0.9  # oldest of the last k days beats naive
        self.assertEqual(self.run_s(self.scored(m)), (0, ""))

    def test_at_limit_is_ok(self):
        self.assertEqual(self.run_s(self.scored([LIM["limit"]] * LIM["min_scored"])), (0, ""))

    def test_reads_only_score_lines(self):
        n = LIM["min_scored"]
        # predict lines and other kinds with mase= are ignored: no pain, and
        # they do not count toward min_scored either.
        noise = [line("predict.merged_prs", i, "expected=3 mase=9") for i in range(n)]
        noise += [line("other", i, "mase=9") for i in range(n)]
        noise += [json.dumps({"part": "x", "kind": "score.merged_prs",
                              "subject": day(i), "msg": "mase=9"}) for i in range(n)]
        self.assertEqual(self.run_s(noise), (0, ""))
        self.assertEqual(self.run_s(noise + self.scored([0.5] * n)), (0, ""))

    def test_first_line_per_day_counts(self):
        n = LIM["min_scored"]
        late = [line("score.merged_prs", i, "mase=9") for i in range(n)]
        self.assertEqual(self.run_s(self.scored([0.5] * n) + late), (0, ""))

    def gapped(self, mid):
        # newest 3 scored days are every second day (gaps between them)
        n, k = LIM["min_scored"], LIM["days"]
        old = self.scored([0.5] * (n - k))
        hi = LIM["limit"] + 0.5
        new = [line("score.merged_prs", n + 2 * j, "mase=%.4f" % (mid if j == 0 else hi))
               for j in range(k)]
        return old + new

    def test_gapped_days_all_over_fire(self):
        rc, raised = self.run_s(self.gapped(LIM["limit"] + 0.5))
        self.assertEqual(rc, 1)
        self.assertIn("--kind predictor_drift", raised)

    def test_gapped_days_one_under_is_ok(self):
        self.assertEqual(self.run_s(self.gapped(LIM["limit"] - 0.1)), (0, ""))

    def test_missing_dir_is_exit_1(self):
        env = dict(os.environ, MASTER_LOG_DIR=os.path.join(self.d, "nope"), PAIN_RAISE="0")
        r = subprocess.run([sys.executable, S], env=env, capture_output=True, timeout=30)
        self.assertEqual(r.returncode, 1)


if __name__ == "__main__":
    unittest.main()
