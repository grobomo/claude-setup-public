#!/usr/bin/env python3
"""Sensor resource-oom also writes the master log (#2898, #1728).
usage: python3 -I tests/pain/test_sensor_resource_oom_master_log.py"""
import json, os, stat, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "resource-oom")
LOW = "MemTotal: 4000000 kB\nMemAvailable: 53000 kB\n"


def run(d, raise_on=True, bad_state=False):
    sig = os.path.join(d, "signal")
    fake = os.path.join(d, "fake-raise")
    with open(fake, "w") as f:
        f.write('#!/bin/sh\necho "$@" > "%s"\n' % sig)
    os.chmod(fake, 0o700)
    mem = os.path.join(d, "meminfo")
    open(mem, "w").write(LOW)
    state = os.path.join(d, "state")
    if bad_state:
        open(state, "w").write("a file, not a dir")  # makedirs fails
    e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "PAIN_MEMINFO_FILE": mem,
         "PAIN_CMD": fake, "XDG_STATE_HOME": state}
    if raise_on:
        e["PAIN_RAISE"] = "1"
    r = subprocess.run([sys.executable, "-I", SENSOR, "c"], env=e,
                       capture_output=True, text=True, timeout=30)
    log = os.path.join(state, "claude-setup", "master-log", "master.jsonl")
    return r, sig, log


class T(unittest.TestCase):
    def test_both(self):
        with tempfile.TemporaryDirectory() as d:
            r, sig, log = run(d)
            self.assertEqual(r.returncode, 1)
            self.assertTrue(os.path.exists(sig))
            lines = open(log).read().splitlines()
            self.assertEqual(len(lines), 1)
            rec = json.loads(lines[0])
            self.assertEqual((rec["part"], rec["kind"], rec["level"]),
                             ("resources", "resource.oom", 2))
            self.assertEqual(rec["subject"], "host memory")

    def test_log_failure_keeps_pain(self):
        with tempfile.TemporaryDirectory() as d:
            r, sig, log = run(d, bad_state=True)
            self.assertEqual(r.returncode, 1)
            self.assertTrue(os.path.exists(sig))
            self.assertFalse(os.path.exists(log))

    def test_plain_run_writes_nothing(self):
        with tempfile.TemporaryDirectory() as d:
            r, sig, log = run(d, raise_on=False)
            self.assertFalse(os.path.exists(sig))
            self.assertFalse(os.path.exists(log))


if __name__ == "__main__":
    unittest.main()
