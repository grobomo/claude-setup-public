#!/usr/bin/env python3
"""write-pain-readings: an error of any type in one sensor prints
one named stderr line, later sensors still run, exit 1 (#3866).
Runs a copy of the tool against stub rewards/verify modules.
usage: python3 -I tests/pain/test_pain_readings_any_error.py
"""
import json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")
READINGS = ["resource-oom", "session-overrun", "worker-pr-stale",
            "data-wiped", "past-due"]
VERDICTS = ["bad-post", "producer-heartbeat", "state-mismatch"]
REWARDS = '''import os
def write_reading(name, value, limit, unit, floor=False):
    if os.environ.get("STUB_RAISE_READING") == name:
        raise RuntimeError("stub boom")
    return {"value": value, "limit": limit, "margin": 0, "unit": unit}
def write_verdict(name, verdict, detail=None):
    if verdict and os.environ.get("STUB_RAISE_VERDICT") == name:
        raise KeyError("stub key")
    return {"verdict": verdict, "clean_runs": 1}
'''


class AnyError(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        pain = os.path.join(d, "modules", "pain")
        os.makedirs(os.path.join(pain, "sensors"))
        os.makedirs(os.path.join(d, "tools"))
        os.makedirs(os.path.join(d, "data"))
        self.tool = os.path.join(d, "tools", "write-pain-readings")
        shutil.copy(TOOL, self.tool)
        self.put(os.path.join(pain, "rewards.py"), REWARDS)
        self.put(os.path.join(pain, "verify.py"), "INPUT_FILES = {}\n")
        for n in VERDICTS:
            self.put(os.path.join(pain, "sensors", n), "")
        f = {k: os.path.join(d, k) for k in
             ("mem", "ps", "prs", "base", "dl", "in")}
        self.put(f["mem"], "MemTotal: 100 kB\nMemAvailable: 50 kB\n")
        self.put(f["ps"], "1 60 claude\n")
        self.put(f["prs"], "[]")
        self.put(f["base"], json.dumps({"files": 0}))
        self.put(f["dl"], json.dumps({"deadlines": [
            {"state": "pending", "due_at": 9e9}]}))
        self.put(f["in"], "")
        self.env = {"PATH": os.environ["PATH"],
                    "PAIN_MEMINFO_FILE": f["mem"],
                    "PAIN_PS_FILE": f["ps"],
                    "PAIN_PRS_FILE": f["prs"],
                    "PAIN_BASELINE_FILE": f["base"],
                    "PAIN_DATA_DIR": os.path.join(d, "data"),
                    "PAIN_DEADLINES_FILE": f["dl"],
                    "PAIN_COMMENTS_FILE": f["in"],
                    "PAIN_BOARD_FILE": f["in"],
                    "PAIN_HUB_TASKS_FILE": f["in"],
                    "PAIN_HEARTBEAT_FILE": f["in"]}

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, path, text):
        with open(path, "w") as f:
            f.write(text)

    def run_tool(self, **extra):
        env = dict(self.env, **extra)
        return subprocess.run([sys.executable, "-I", self.tool],
                              env=env, capture_output=True,
                              text=True, timeout=120)

    def test_no_error_exit0(self):
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stderr, "")
        for n in READINGS + VERDICTS:
            self.assertIn(n + " ", r.stdout)

    def test_any_type_named_others_run(self):
        r = self.run_tool(STUB_RAISE_READING="session-overrun",
                          STUB_RAISE_VERDICT="bad-post")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        err = r.stderr.splitlines()
        p = "write-pain-readings: "
        self.assertEqual(err, [
            p + "session-overrun: RuntimeError: stub boom",
            p + "bad-post: KeyError: 'stub key'"])
        out = r.stdout.splitlines()
        for n in READINGS + VERDICTS:
            hit = [x for x in out if x.startswith(n + " ")]
            want = 0 if n in ("session-overrun", "bad-post") else 1
            self.assertEqual(len(hit), want, (n, out))


if __name__ == "__main__":
    unittest.main()
