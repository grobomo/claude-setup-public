"""run-task writes job.started / job.done / job.failed master-log
lines (#2938, part of #1728), and the log never changes the exit code.
Run: python3 -I tests/runner/test_run_task_master_log.py
Reuses the fake hub + fake claude of test_run_task.py; MASTER_LOG_DIR
is a temp dir. RUN_TASK_PATH points at a mutated copy."""
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_run_task as base  # noqa: E402


class MasterLog(unittest.TestCase):
    def setUp(self):
        self.h = base.RunTask("test_done_completes_lease")
        self.h.setUp()
        self.addCleanup(self.h.tearDown)
        self.ml = tempfile.mkdtemp(dir=self.h.t)
        self.h.env.update(MASTER_LOG_DIR=self.ml, MASTER_LOG_JOURNAL="0")
        self.h.env.pop("MASTER_LOG_OFF", None)

    def lines(self):
        p = os.path.join(self.ml, "master.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f if x.strip()]

    def kinds(self):
        return [(r["kind"], r["part"]) for r in self.lines()]

    def check(self, want_rc, end_kind, **kw):
        rc, _, err = self.h.run_task(**kw)
        self.assertEqual(rc, want_rc, err)
        self.assertEqual(self.kinds(), [("job.started", "jobs"),
                                        (end_kind, "jobs")])
        subj = "builder:" + self.h.task
        self.assertEqual({r["subject"] for r in self.lines()}, {subj})
        return self.lines()

    def test_good_run_started_and_done(self):
        ls = self.check(0, "job.done", steps=self.h.handoff("done"))
        self.assertEqual(ls[1]["level"], 1)

    def test_failing_run_failed(self):
        ls = self.check(1, "job.failed", steps=[{"exit": 1}])
        self.assertEqual(ls[1]["level"], 2)
        self.assertIn("is_error", ls[1]["msg"])

    def test_exit_143_failed(self):
        ls = self.check(1, "job.failed", steps=[{"die": 143}])
        self.assertIn("exit 143", ls[1]["msg"])

    def test_real_timeout_failed(self):
        p = os.path.join(self.h.roles, "builder.json")
        role = json.loads(base.rd(p))
        role.update(time_limit_s=1, kill_after_s=1)
        base.wr(p, role)
        ls = self.check(1, "job.failed", block=True)
        self.assertIn("exit 124", ls[1]["msg"])  # timeout(1) exits 124

    def test_broken_master_log_keeps_exit_code(self):
        bad = os.path.join(self.h.t, "bad-master-log")
        with open(bad, "w") as f:
            f.write("import sys\nsys.exit(9)\n")
        self.h.env["RUN_TASK_MASTER_LOG"] = bad
        rc, _, err = self.h.run_task(self.h.handoff("done"))
        self.assertEqual(rc, 0, err)
        self.assertEqual(self.lines(), [])

    def test_not_started_writes_nothing(self):
        os.mkdir(os.path.join(self.h.t, "run"))  # RUN_DIR exists: exit 2
        rc, _, err = self.h.run_task(self.h.handoff("done"))
        self.assertEqual(rc, 2, err)
        self.assertEqual(self.lines(), [])


if __name__ == "__main__":
    unittest.main()
