#!/usr/bin/env python3
"""Each fast-lane launcher passes ExecStopPost=log-detached-result NAME to
systemd-run, and a failed pass writes one job.failed line (#3281, part of
#1728). Fake systemd-run and systemctl; no unit is started."""
import glob, os, shutil, subprocess, tempfile, unittest

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FAST = os.path.join(ROOT, "modules", "clock", "user-jobs-fast.d")
HELPER = os.path.join(ROOT, "modules", "clock", "log-detached-result")
NAMES = ["brief-manager-pr", "claude-flow", "claude-route-now", "deadline-tick", "pain-restarts",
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

    def pass_run(self, body, cap="1"):
        """Run claude-route-now --pass with a stub router, then the ExecStopPost
        helper as systemd would (#3584). Returns (rc, master log lines)."""
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        os.mkdir(d + "/log"); os.mkdir(d + "/home")
        open(d + "/router.py", "w").write(body)
        env = dict(os.environ, HOME=d + "/home", MASTER_LOG_DIR=d + "/log",
                   CLOCK_STATE_DIR=d + "/state", ROUTE_NOW_CAP=cap,
                   ROUTE_NOW_ROUTER=d + "/router.py", MASTER_LOG_JOURNAL="0")
        r = subprocess.run(["bash", os.path.join(FAST, "claude-route-now"), "--pass"],
                           env=env, capture_output=True, text=True, timeout=60)
        if r.returncode != 0:
            subprocess.run(["sh", HELPER, "claude-route-now"], timeout=30,
                           env=dict(env, SERVICE_RESULT="exit-code", EXIT_STATUS=str(r.returncode)))
        p = d + "/log/master.jsonl"
        return r.returncode, (open(p).read().splitlines() if os.path.exists(p) else [])

    def test_cut_pass_exits_0_and_logs_job_cut(self):
        rc, lines = self.pass_run("import time\ntime.sleep(30)\n")
        self.assertEqual(rc, 0)
        cut = [l for l in lines if "job.cut" in l]
        self.assertEqual(len(cut), 1, lines)
        self.assertIn('"level": 1', cut[0].replace('"level":1', '"level": 1'))
        self.assertIn("ROUTE_NOW_CAP=1s", cut[0])
        self.assertEqual([l for l in lines if "job.failed" in l], [])

    def test_failing_pass_still_exits_1_with_one_failed_line(self):
        rc, lines = self.pass_run("import sys\nsys.exit(1)\n")
        self.assertEqual(rc, 1)
        self.assertEqual(len([l for l in lines if "job.failed" in l]), 1, lines)
        self.assertEqual([l for l in lines if "job.cut" in l], [])

    # #3806: --no-block, and a deactivating (or active) unit skips.
    SEVEN = ["claude-flow", "claude-route-now", "deadline-tick", "pain-restarts",
             "run-master-log-rules", "secretary", "task-line-writer"]

    def launch(self, state):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        rec = '#!/bin/bash\nprintf "%s\\n" "$*" >> "$T/argv"\n'
        ctl = '#!/bin/sh\n[ -n "$ST" ] && echo "$ST"\n[ "$ST" = active ] || exit 3\n'
        for n, body in (("run", rec), ("ctl", ctl)):
            p = os.path.join(d, n)
            open(p, "w").write(body)
            os.chmod(p, 0o755)
        os.mkdir(d + "/home")
        env = dict(os.environ, HOME=d + "/home", T=d, ST=state, SYSTEMD_RUN=d + "/run",
                   SYSTEMCTL=d + "/ctl", CLOCK_STATE_DIR=d + "/state")
        out = {}
        for n in self.SEVEN:
            r = subprocess.run(["bash", os.path.join(FAST, n)], env=env,
                               capture_output=True, text=True, timeout=30)
            self.assertEqual(r.returncode, 0, (n, r.stderr))
            out[n] = r.stdout
        argv = d + "/argv"
        return out, (open(argv).read().splitlines() if os.path.exists(argv) else [])

    def test_each_launcher_passes_no_block(self):
        out, argv = self.launch("inactive")
        self.assertEqual(len(argv), 7, argv)
        for a in argv:
            self.assertIn("--no-block", a.split(), a)

    def test_deactivating_or_active_unit_skips(self):
        for st in ("deactivating", "active"):
            out, argv = self.launch(st)
            self.assertEqual(argv, [], st)
            for n, o in out.items():
                self.assertEqual(len([l for l in o.splitlines() if "skipped" in l]), 1, (st, n, o))

    def test_jobs_rule_job_cut_level_1_then_2(self):
        import json
        rules = json.load(open(os.path.join(ROOT, "modules", "pain", "master-log-rules", "jobs.json")))["rules"]
        r = [x for x in rules if x["kind"] == "job.cut"]
        self.assertEqual(len(r), 1)
        self.assertEqual(r[0]["level"], 1)
        self.assertEqual(r[0]["threshold"], {"count": 6, "window_s": 3600, "level": 2})


if __name__ == "__main__":
    unittest.main()
