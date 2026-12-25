#!/usr/bin/env python3
"""write-pain-readings stores worker-pr-stale with a signed margin (#3085);
PAIN_INPUTS_DIR fallback when PAIN_PRS_FILE is unset (#3096).
usage: python3 -I tests/pain/test_pain_readings_worker_pr_stale.py
"""
import json, os, subprocess, sys, tempfile, time, unittest
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")


def pr(n, hours, draft=False):
    t = datetime.fromtimestamp(time.time() - hours * 3600, timezone.utc)
    return {"number": n, "isDraft": draft, "labels": [],
            "createdAt": t.strftime("%Y-%m-%dT%H:%M:%SZ")}


class Readings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.prs = os.path.join(d, "prs.json")
        self.ps = os.path.join(d, "ps")
        with open(self.ps, "w") as f:
            f.write("10 60 claude\n")
        self.store = os.path.join(d, "rewards")
        self.out = os.path.join(self.store, "worker-pr-stale.json")

    def tearDown(self):
        self.tmp.cleanup()

    def run_tool(self, rows=None, raw=None, missing=False, inputs=None):
        if not missing:
            with open(self.prs, "w") as f:
                f.write(raw if raw is not None else json.dumps(rows))
        env = {"PATH": os.environ["PATH"], "PAIN_PS_FILE": self.ps,
               "PAIN_REWARDS_DIR": self.store, "PAIN_PR_LIMIT_H": "4",
               "PAIN_PRS_FILE": self.prs}
        if inputs is not None:
            env["PAIN_INPUTS_DIR"] = inputs
            del env["PAIN_PRS_FILE"]
        return subprocess.run([sys.executable, "-I", TOOL], env=env,
                              capture_output=True, text=True)

    def rec(self):
        with open(self.out) as f:
            return json.load(f)

    def test_one_hour_old_pr_margin_3(self):
        self.run_tool([pr(1, 1)])
        d = self.rec()
        self.assertEqual((d["value"], d["limit"], d["margin"], d["unit"]),
                         (1, 4, 3, "hours"))

    def test_four_hour_old_pr_margin_0(self):
        self.run_tool([pr(1, 4), pr(2, 1)])
        self.assertEqual(self.rec()["margin"], 0)

    def test_draft_pr_is_ignored(self):
        self.run_tool([pr(1, 9, draft=True), pr(2, 1)])
        self.assertEqual(self.rec()["margin"], 3)

    def test_no_prs_is_full_headroom(self):
        self.run_tool([])
        d = self.rec()
        self.assertEqual((d["value"], d["margin"]), (0, 4))

    def test_missing_file_skips_only_this_reading(self):
        r = self.run_tool(missing=True)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stderr.count("worker-pr-stale"), 1)
        self.assertFalse(os.path.exists(self.out))
        so = os.path.join(self.store, "session-overrun.json")
        self.assertTrue(os.path.exists(so))

    def test_bad_input_stores_nothing(self):
        for raw in ("{}", "not json", '[{"isDraft": false}]', "[1]"):
            r = self.run_tool(raw=raw)
            self.assertEqual(r.returncode, 1, raw)
            self.assertIn("worker-pr-stale", r.stderr)
            self.assertFalse(os.path.exists(self.out))

    def inputs_dir(self, rows, age=0):
        d = os.path.join(self.tmp.name, "inputs")
        os.makedirs(d, exist_ok=True)
        p = os.path.join(d, "worker-pr-stale")
        with open(p, "w") as f:
            json.dump(rows, f)
        t = time.time() - age
        os.utime(p, (t, t))
        return d

    def test_inputs_dir_fresh_file_used(self):
        d = self.inputs_dir([pr(1, 1)])
        r = self.run_tool([pr(1, 9)], inputs=d)
        self.assertNotIn("worker-pr-stale", r.stderr)
        self.assertEqual(self.rec()["margin"], 3)

    def test_inputs_dir_stale_file_one_line(self):
        d = self.inputs_dir([pr(1, 1)], age=400)
        r = self.run_tool([pr(1, 1)], inputs=d)
        self.assertEqual(r.returncode, 1)
        lines = [x for x in r.stderr.splitlines() if "worker-pr-stale" in x]
        self.assertEqual(len(lines), 1, r.stderr)
        self.assertIn("older than 300s", lines[0])
        self.assertFalse(os.path.exists(self.out))
        so = os.path.join(self.store, "session-overrun.json")
        self.assertTrue(os.path.exists(so))

    def test_prs_file_wins_over_inputs_dir(self):
        d = self.inputs_dir([pr(1, 9)])
        with open(self.prs, "w") as f:
            json.dump([pr(1, 1)], f)
        env = {"PATH": os.environ["PATH"], "PAIN_PS_FILE": self.ps,
               "PAIN_REWARDS_DIR": self.store, "PAIN_PR_LIMIT_H": "4",
               "PAIN_PRS_FILE": self.prs, "PAIN_INPUTS_DIR": d}
        subprocess.run([sys.executable, "-I", TOOL], env=env,
                       capture_output=True, text=True)
        self.assertEqual(self.rec()["margin"], 3)


if __name__ == "__main__":
    unittest.main()
