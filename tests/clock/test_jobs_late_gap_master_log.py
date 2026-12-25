#!/usr/bin/env python3
"""Clock writes job.late on a held lock and job.gap on missed ticks
(#2937, part of #1728)."""
import fcntl, json, os, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402


class Hub:
    def call(self, method, path, body=None, key=None):
        return {}


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.sd = os.path.join(self.d.name, "state")
        self.xdg = os.path.join(self.d.name, "xdg")
        self.env = dict(os.environ)
        for k in ("MASTER_LOG_DIR", "MASTER_LOG_OFF"):
            os.environ.pop(k, None)
        os.environ["XDG_STATE_HOME"] = self.xdg

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.env)
        self.d.cleanup()

    def events(self):
        p = os.path.join(self.xdg, "claude-setup", "master-log",
                         "master.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f if x.strip()]

    def kinds(self, kind):
        return [e for e in self.events() if e["kind"] == kind]

    def set_ts(self, age_s):
        os.makedirs(self.sd, exist_ok=True)
        with open(os.path.join(self.sd, "ticks.ts"), "w") as f:
            f.write("%d\n" % (time.time() - age_s))

    def test_held_lock_writes_job_late(self):
        os.makedirs(self.sd)
        job = {"name": "j1", "error": None, "path": "/bin/true",
               "timeout": 5}
        with open(os.path.join(self.sd, "j1.lock"), "w") as held:
            fcntl.flock(held, fcntl.LOCK_EX)
            r = jobs.run_job(job, self.sd, Hub(), 1)
        self.assertEqual(r, "locked")
        late = self.kinds("job.late")
        self.assertEqual(len(late), 1, self.events())
        self.assertEqual((late[0]["part"], late[0]["subject"],
                          late[0]["level"]), ("jobs", "j1", 2))

    def test_old_ts_writes_one_gap(self):
        self.set_ts(40 * 60)
        jobs.next_tick(self.sd)
        gap = self.kinds("job.gap")
        self.assertEqual(len(gap), 1, self.events())
        self.assertEqual((gap[0]["subject"], gap[0]["level"]),
                         ("clock", 2))
        self.assertIn("40 min", gap[0]["msg"])
        jobs.next_tick(self.sd)  # ts now fresh: no second line
        self.assertEqual(len(self.kinds("job.gap")), 1)

    def test_recent_ts_writes_none(self):
        self.set_ts(15 * 60)
        jobs.next_tick(self.sd)
        self.assertEqual(self.kinds("job.gap"), [])

    def test_first_and_bad_ts_write_none(self):
        jobs.next_tick(self.sd)
        with open(os.path.join(self.sd, "ticks.ts"), "w") as f:
            f.write("junk\n")
        self.assertEqual(jobs.next_tick(self.sd), 2)
        self.assertEqual(self.kinds("job.gap"), [])

    def test_broken_master_log_never_fails_tick(self):
        old = jobs.MASTER_LOG
        jobs.MASTER_LOG = "/nonexistent/master-log"
        try:
            self.set_ts(40 * 60)
            self.assertEqual(jobs.next_tick(self.sd), 1)
        finally:
            jobs.MASTER_LOG = old


if __name__ == "__main__":
    unittest.main()
