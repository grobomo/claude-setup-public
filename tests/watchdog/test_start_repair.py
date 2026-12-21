#!/usr/bin/env python3
"""Unit tests for modules/watchdog/start-repair and watchdog.py (#1788)."""
import fcntl, json, os, subprocess, sys, tempfile, unittest

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W = os.path.join(REPO, "modules", "watchdog")


class StartRepair(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        d = self.t.name
        self.clock, self.log, self.pings = (os.path.join(d, n) for n in ("clock", "log", "pings"))
        open(self.clock, "w").write("1700000000\n")
        ping = os.path.join(d, "ping")
        open(ping, "w").write('#!/bin/sh\necho "$@" >> %s\n' % self.pings)
        os.chmod(ping, 0o755)
        self.env = dict(os.environ, WATCHDOG_STATE=d, HUB_CLOCK_FILE=self.clock, DEADMAN_PING=ping,
                        REPAIR_START_CMD="sh -c 'echo start >> %s'" % self.log)

    def tearDown(self):
        self.t.cleanup()

    def run_it(self, *checks, env=None):
        return subprocess.run([os.path.join(W, "start-repair")] + list(checks), env=env or self.env,
                              capture_output=True, text=True).returncode

    def test_start_records_stamp_and_names(self):
        self.assertEqual(self.run_it("hub", "disk"), 0)
        self.assertEqual(json.load(open(os.path.join(self.t.name, "repair-starts.json"))), [1700000000])
        self.assertEqual(open(os.path.join(self.t.name, "repair-checks")).read(), "hub\ndisk\n")

    def test_cap_sends_fail_ping(self):
        for _ in range(4):
            self.assertEqual(self.run_it("hub"), 0)
        self.assertEqual(self.run_it("hub"), 4)
        self.assertEqual(open(self.pings).read(), "fail\n")
        self.assertEqual(len(open(self.log).read().split()), 4)

    def test_cap_is_rolling_24h(self):
        json.dump([1700000000 - 86400] * 4, open(os.path.join(self.t.name, "repair-starts.json"), "w"))
        self.assertEqual(self.run_it("hub"), 0)

    def test_broken_starts_file_does_not_block(self):
        open(os.path.join(self.t.name, "repair-starts.json"), "w").write("{not json")
        self.assertEqual(self.run_it("hub"), 0)

    def test_lock_held_means_busy(self):
        with open(os.path.join(self.t.name, "repair.lock"), "a") as f:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.assertEqual(self.run_it("hub"), 3)
        self.assertFalse(os.path.exists(self.log))

    def test_failed_start_is_not_counted(self):
        env = dict(self.env, REPAIR_START_CMD="false")
        self.assertEqual(self.run_it("hub", env=env), 1)
        self.assertFalse(os.path.exists(os.path.join(self.t.name, "repair-starts.json")))


class Watchdog(unittest.TestCase):
    def test_counts_and_reason(self):
        with tempfile.TemporaryDirectory() as d:
            checks, calls = os.path.join(d, "c"), os.path.join(d, "calls")
            os.mkdir(checks)
            for name, body in (("a", "echo ok"), ("b", "echo broken; exit 1"), ("x.txt", "exit 1")):
                p = os.path.join(checks, name)
                open(p, "w").write("#!/bin/sh\n%s\n" % body)
                os.chmod(p, 0o755 if name != "x.txt" else 0o644)
            sr = os.path.join(d, "sr")
            open(sr, "w").write('#!/bin/sh\necho "$@" >> %s\n' % calls)
            os.chmod(sr, 0o755)
            env = dict(os.environ, WATCHDOG_CHECKS=checks, WATCHDOG_STATE=d, START_REPAIR=sr)
            out = subprocess.run(["python3", "-I", os.path.join(W, "watchdog.py")], env=env,
                                 capture_output=True, text=True).stdout
            self.assertIn("b: fail broken", out)
            self.assertNotIn("x.txt", out)  # not executable: skipped
            self.assertEqual(json.load(open(os.path.join(d, "state.json"))), {"a": 0, "b": 1})
            subprocess.run(["python3", "-I", os.path.join(W, "watchdog.py")], env=env, capture_output=True)
            self.assertEqual(open(calls).read(), "b\n")


if __name__ == "__main__":
    unittest.main()
