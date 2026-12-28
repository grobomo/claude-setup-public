"""Tests for modules/runner/post-plan-to-log-issue (#3684)."""
import json
import os
import shutil
import stat
import subprocess
import tempfile
import unittest

REPO = os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))))
WRAP = os.path.join(REPO, "modules", "runner", "post-plan-to-log-issue")
JOB = os.path.join(REPO, "modules", "clock", "user-jobs-fast.d",
                   "planner-run")

# Fake gh: logs argv; "issue create" prints an issue URL (or fails).
GH = """#!/bin/bash
echo "gh $*" >> "$LOG"
[ -n "$GH_FAIL" ] && { echo boom >&2; exit 1; }
echo "https://github.com/o/r/issues/77"
"""
# Fake say: logs argv and the -F file body; exit/stderr from env.
SAY = """#!/bin/bash
f=""; a=("$@")
for i in "${!a[@]}"; do
  [ "${a[$i]}" = -F ] && f=${a[$((i+1))]}
done
echo "say $* BODY=$(cat "$f")" >> "$LOG"
[ -n "$SAY_ERR" ] && echo "$SAY_ERR" >&2
exit "${SAY_RC:-0}"
"""


class PostPlanToLogIssue(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.log = os.path.join(self.d, "log")
        self.state = os.path.join(self.d, "state")
        for name, body in (("gh", GH), ("say", SAY)):
            p = os.path.join(self.d, name)
            with open(p, "w") as f:
                f.write(body)
            os.chmod(p, 0o755)
        self.plan = os.path.join(self.d, "plan.md")
        with open(self.plan, "w") as f:
            f.write("PLAN-TEXT\n")
        self.pl = os.path.join(self.state, "plan-log.json")

    def run_wrap(self, **extra):
        env = dict(os.environ, LOG=self.log, STATE_DIR=self.state,
                   PLAN_LOG_GH=os.path.join(self.d, "gh"),
                   PLAN_LOG_SAY_CMD=os.path.join(self.d, "say"),
                   REPO="o/r", **extra)
        return subprocess.run([WRAP, "--as", "L4 planner", "#20", "-F",
                               self.plan], env=env, capture_output=True,
                              text=True)

    def lines(self):
        try:
            return open(self.log).read().splitlines()
        except OSError:
            return []

    def test_first_run_creates_then_second_reuses(self):
        r = self.run_wrap()
        self.assertEqual(r.returncode, 0, r.stderr)
        log = self.lines()
        creates = [x for x in log if x.startswith("gh issue create")]
        self.assertEqual(len(creates), 1)
        self.assertFalse([x for x in log if "board" in x and "add" in x])
        self.assertEqual(json.load(open(self.pl)), {"20": 77})
        self.assertEqual(stat.S_IMODE(os.stat(self.pl).st_mode), 0o600)
        self.assertEqual([x for x in os.listdir(self.state)],
                         ["plan-log.json"])  # temp file renamed
        says = [x for x in log if x.startswith("say")]
        self.assertEqual(says, [
            "say --as L4 planner #20 -F %s BODY=Plan log: #77"
            % says[0].split("-F ")[1].split(" ")[0],
            "say --as L4 planner #77 -F %s BODY=PLAN-TEXT" % self.plan])
        os.remove(self.log)
        r = self.run_wrap()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.lines(), [
            "say --as L4 planner #77 -F %s BODY=PLAN-TEXT" % self.plan])

    def test_failed_create_exits_1_posts_nothing(self):
        r = self.run_wrap(GH_FAIL="1")
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(self.pl))
        self.assertFalse([x for x in self.lines() if x.startswith("say")])

    def test_bad_json_or_no_key_counts_as_no_file(self):
        os.makedirs(self.state)
        for content in ("{not json", '{"21": 5}'):
            with open(self.pl, "w") as f:
                f.write(content)
            if os.path.exists(self.log):
                os.remove(self.log)
            r = self.run_wrap()
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(len([x for x in self.lines()
                                  if x.startswith("gh issue create")]), 1)
            self.assertEqual(json.load(open(self.pl))["20"], 77)
        self.assertEqual(json.load(open(self.pl))["21"], 5)  # kept

    def test_post_exit_and_stderr_pass_through(self):
        os.makedirs(self.state)
        with open(self.pl, "w") as f:
            json.dump({"20": 77}, f)
        r = self.run_wrap(SAY_RC="3", SAY_ERR="no ask marker")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(r.stderr, "no ask marker\n")

    def test_job_file_sets_post_cmd(self):
        job = open(JOB).read()
        self.assertIn('--setenv=PLANNER_POST_CMD='
                      '"$r/runner/post-plan-to-log-issue"', job)
        # the setenv must come before the command systemd-run starts
        self.assertLess(job.index("PLANNER_POST_CMD"),
                        job.index("/usr/bin/flock"))


if __name__ == "__main__":
    unittest.main()
