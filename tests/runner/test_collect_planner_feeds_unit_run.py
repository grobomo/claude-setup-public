"""last_error of modules/runner/collect-planner-feeds quotes only
the failed run (#3966, part of #1728).
Run: python3 -I tests/runner/test_collect_planner_feeds_unit_run.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FEEDS = os.path.join(REPO, "modules", "runner", "collect-planner-feeds")
GOOD = ["Starting job.service - the job...",
        "step one done",
        "Finished job.service - the job (failure count 0).",
        "job.service: Deactivated successfully."]
FAILED = ["Starting job.service - the job...",
          "job.service: Failed with result 'exit-code'."]


class T(unittest.TestCase):
    def fact(self, log, master=None):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)

        def w(n, t):
            with open(os.path.join(d, n), "w") as f:
                f.write(t)
            return "cat " + os.path.join(d, n)
        env = dict(os.environ, STATE_DIR=os.path.join(d, "s"),
                   MASTER_LOG_DIR=os.path.join(d, "m"))
        for n in ("PLAN", "CARDS", "CI", "TITLES", "CASES", "MAINLOG",
                  "PAIN"):
            env["PLANNER_FEED_%s_CMD" % n] = "true"
        env["PLANNER_FEED_UNITFAIL_CMD"] = "true"
        env["PLANNER_FEED_UNITS_CMD"] = w(
            "u", "job.service: Failed with result 'exit-code'.\n")
        env["PLANNER_FEED_UNITLOG_CMD"] = "sh -c 'cat \"$0\"' " + os.path.join(d, "l")
        w("l", "\n".join(log) + "\n")
        if master:
            os.makedirs(env["MASTER_LOG_DIR"])
            with open(os.path.join(env["MASTER_LOG_DIR"],
                                   "master.jsonl"), "w") as f:
                f.write(json.dumps({"kind": "job.failed", "level": 2,
                                    "subject": "job", "msg": master})
                        + "\n")
        p = subprocess.run([FEEDS, "--state-dir", env["STATE_DIR"]],
                           env=env, capture_output=True, text=True,
                           timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        with open(p.stdout.strip()) as f:
            rs = {r["key"]: r["fact"] for r in map(json.loads, f)}
        return rs["unit-job.service"]

    def test_good_run_before_failed_run_not_quoted(self):
        f = self.fact(GOOD + FAILED)
        self.assertIn("result: exit-code", f)  # the journal was read
        self.assertNotIn("Finished", f)
        self.assertNotIn("step one", f)
        self.assertNotIn("failure count", f)

    def test_failed_run_error_line_is_quoted(self):
        f = self.fact(GOOD + [FAILED[0], "boom: disk full", FAILED[1]])
        self.assertIn("last: boom: disk full", f)

    def test_deactivated_never_picked(self):
        self.assertNotIn("Deactivated", self.fact(GOOD + FAILED))

    def test_master_log_reason_when_set(self):
        f = self.fact(GOOD + FAILED, master="the real reason")
        self.assertIn("last: the real reason", f)
        self.assertNotIn("Finished", f)


if __name__ == "__main__":
    unittest.main()
