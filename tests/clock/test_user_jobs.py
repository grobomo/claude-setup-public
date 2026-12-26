#!/usr/bin/env python3
"""Tests for jobs.py --run-due (#2536): user-jobs.d runs with HOME; no hub -> one stderr pain line, exit 0."""
import os, shutil, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
JOBS = os.path.join(ROOT, "modules", "clock", "jobs.py")


class T(unittest.TestCase):
    def run_due(self, jd, home):
        env = {"PATH": "/usr/bin:/bin", "HOME": home, "CLOCK_JOBS_DIR": jd,
               "CLOCK_STATE_DIR": os.path.join(home, "state"),
               "HUB_SOCK": os.path.join(home, "no-hub.sock")}
        return subprocess.run(["python3", "-I", JOBS, "--run-due"], env=env,
                              capture_output=True, text=True, timeout=60)

    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.home = self.d.name
        self.jd = os.path.join(self.home, "user-jobs.d")
        os.mkdir(self.jd)

    def tearDown(self):
        self.d.cleanup()

    def job(self, name, body):
        p = os.path.join(self.jd, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        with open(p + ".json", "w") as f:
            f.write('{"every": 1, "timeout": 10}')

    def test_runs_job_with_home(self):
        self.job("touch-ran", 'echo ok > "$HOME/ran"')
        r = self.run_due(self.jd, self.home)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(os.path.exists(os.path.join(self.home, "ran")))

    def test_no_hub_one_pain_line_exit_0(self):
        self.job("touch-ran", 'echo ok > "$HOME/ran"')
        r = self.run_due(self.jd, self.home)
        self.assertEqual(r.returncode, 0)
        lines = r.stderr.strip().splitlines()
        self.assertEqual(len(lines), 1, r.stderr)
        self.assertIn("clock-user-jobs: pain: hub not answering", lines[0])

    def test_failed_job_pain_on_stderr_exit_0(self):
        self.job("bad", "exit 3")
        r = self.run_due(self.jd, self.home)
        self.assertEqual(r.returncode, 0)
        self.assertIn("Clock job bad: exit 3", r.stderr)

    def test_sweep_loads_comms_app_env(self):
        m = os.path.join(self.home, "modules")
        jd = os.path.join(m, "clock", "user-jobs.d")
        cw = os.path.join(m, "claude", "continuous-work")
        os.makedirs(jd)
        os.makedirs(cw)
        src = os.path.join(ROOT, "modules", "clock", "user-jobs.d")
        for n in ("sweep-needs-you", "sweep-needs-you.json"):
            shutil.copy(os.path.join(src, n), jd)
        with open(os.path.join(cw, "sweep-needs-you.py"), "w") as f:
            f.write('import os\nopen(os.environ["HOME"]+"/seen","w")'
                    '.write(os.environ.get("COMMS_REPO","none"))\n')
        cfg = os.path.join(self.home, ".config", "claude-setup")
        os.makedirs(cfg)
        with open(os.path.join(cfg, "comms-app.env"), "w") as f:
            f.write("COMMS_REPO=o/r\n")
        r = subprocess.run([os.path.join(jd, "sweep-needs-you"), "--run"],
                           env={"HOME": self.home, "PATH": "/usr/bin:/bin"},
                           capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(os.path.join(self.home, "seen")) as f:
            self.assertEqual(f.read(), "o/r")

    def test_jobs_d_lacks_moved_jobs(self):
        left = os.listdir(os.path.join(ROOT, "modules", "clock", "jobs.d"))
        for n in ("sweep-needs-you", "manager-reminders"):
            self.assertNotIn(n, left)

    def test_cleanups_has_the_job(self):
        with open(os.path.join(ROOT, "modules", "monitoring", "cleanups", "run-cleanups.sh")) as f:
            line = [l for l in f if l.startswith("clock-user-jobs ")]
        self.assertEqual(len(line), 1)
        self.assertTrue(line[0].startswith("clock-user-jobs 900 "))
        self.assertIn("CLOCK_JOBS_DIR=$R/modules/clock/user-jobs.d", line[0])
        self.assertIn("jobs.py --run-due", line[0])


if __name__ == "__main__":
    unittest.main()
