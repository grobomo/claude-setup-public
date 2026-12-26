#!/usr/bin/env python3
"""Each fast-lane launcher passes ExecStopPost=log-detached-result NAME to
systemd-run, and a failed pass writes one job.failed line (#3281, part of
#1728). Fake systemd-run and systemctl; no unit is started."""
import glob, os, shutil, subprocess, tempfile, unittest

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FAST = os.path.join(ROOT, "modules", "clock", "user-jobs-fast.d")
HELPER = os.path.join(ROOT, "modules", "clock", "log-detached-result")
NAMES = ["claude-flow", "claude-route-now", "deadline-tick", "pain-restarts",
         "run-health-checks", "run-master-log-rules", "secretary", "task-line-writer"]

FAKE_RUN = """#!/bin/bash
# records the ExecStopPost property, then plays a failed pass (exit 1)
for a in "$@"; do
  case $a in ExecStopPost=*) stop=${a#ExecStopPost=} ;; esac
  case $a in --setenv=CLOCK_STATE_DIR=/*) echo "$a" >> "$T/setenv" ;; esac
done
printf '%s\\n' "$stop" >> "$T/stop"
SERVICE_RESULT=exit-code EXIT_STATUS=1 $stop
"""


class T(unittest.TestCase):
    def run_all(self, only=None):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        for n, body in (("run", FAKE_RUN), ("ctl", "#!/bin/sh\nexit 3\n")):
            p = os.path.join(d, n)
            open(p, "w").write(body)
            os.chmod(p, 0o755)
        home = os.path.join(d, "home"); os.mkdir(home)
        env = dict(os.environ, HOME=home, T=d, SYSTEMD_RUN=d + "/run",
                   SYSTEMCTL=d + "/ctl", MASTER_LOG_DIR=d + "/log",
                   CLOCK_STATE_DIR=d + "/state")
        os.mkdir(d + "/log")
        for n in only or NAMES:
            r = subprocess.run(["bash", os.path.join(FAST, n)], env=env,
                               capture_output=True, text=True, timeout=30)
            self.assertEqual(r.returncode, 0, (n, r.stderr))
        return d

    def test_all_launchers_pass_helper(self):
        d = self.run_all()
        got = sorted(open(d + "/stop").read().split("\n")[:-1])
        want = sorted("%s %s" % (HELPER, n) for n in NAMES)
        self.assertEqual([os.path.realpath(g.split()[0]) + " " + g.split()[1] for g in got], want)

    def test_all_launchers_pass_state_dir(self):
        d = self.run_all()
        got = open(d + "/setenv").read().splitlines()
        self.assertEqual(got, ["--setenv=CLOCK_STATE_DIR=" + d + "/state"] * len(NAMES))

    def test_helper_writes_last_each_result(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        os.mkdir(d + "/log")
        for res in ("success", "timeout"):
            env = dict(os.environ, SERVICE_RESULT=res, MASTER_LOG_DIR=d + "/log",
                       CLOCK_STATE_DIR=d + "/st")
            subprocess.run(["sh", HELPER, "jobx"], env=env, timeout=30)
            txt = open(d + "/st/jobx.last").read()
            self.assertRegex(txt, r"^result=%s time=\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\n$" % res)
        self.assertEqual(os.listdir(d + "/st"), ["jobx.last"])

    def test_failed_pass_logs_one_failed_line_each(self):
        d = self.run_all(["secretary"])
        txt = "".join(open(f).read() for f in glob.glob(d + "/log/master.jsonl"))
        lines = [l for l in txt.splitlines() if "job.failed" in l]
        self.assertEqual(len(lines), 1, txt)
        self.assertIn("secretary", lines[0])


if __name__ == "__main__":
    unittest.main()
