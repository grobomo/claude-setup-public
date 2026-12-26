#!/usr/bin/env python3
"""Detector dedupe (#2306, Phase 3 plan "Detection"): the timer step runs
tools/pain-raise --retry-s 0 every tick; the same pain must not open a new
case each tick. usage: python3 -I tests/pain/test_detector_dedupe.py

Real tools/pain-raise against modules/hub/stub/hub-stub.py on a temp socket
and a temp spool. Dedupe is the fingerprint (modules/pain/fingerprint.py):
digits and hashes in the subject are masked, and the hub merges a repeat
fingerprint into its open case. Each tick has a new random key, so the key
does not dedupe here. Sensors: ci-failing, tool-crash, state-mismatch.
"""
import json, os, shutil, socket, subprocess, sys, tempfile, threading, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TOOL = os.path.join(ROOT, "tools", "pain-raise")
STUB = os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py")
SENSORS = os.path.join(ROOT, "modules", "pain", "sensors")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import hubclient  # noqa: E402


class DetectorDedupe(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sock = os.path.join(self.tmp, "hub.sock")
        self.spool = os.path.join(self.tmp, "spool")
        self.proc = None

    def tearDown(self):
        if self.proc:
            self.proc.kill()
            self.proc.wait()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def start(self):
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        self.proc = subprocess.Popen([sys.executable, "-I", STUB, "--socket", self.sock, "--test-mode"], env=env)
        for _ in range(100):
            s = socket.socket(socket.AF_UNIX)
            try:
                s.connect(self.sock)
                return
            except OSError:
                threading.Event().wait(0.1)
            finally:
                s.close()
        self.fail("stub did not start")

    def env(self, **extra):
        return dict(os.environ, PAIN_SPOOL_DIR=self.spool, HUB_SOCKET=self.sock,
                    HUB_AGENT_TOKEN="pain-raise", **extra)

    def tick(self, subject, *more):
        r = subprocess.run([sys.executable, "-I", TOOL, "--retry-s", "0", "--kind", "ci_failing",
                            "--source", "rca.0002", "--subject", subject] + list(more),
                           env=self.env(), capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout

    def cases(self):
        st, out = hubclient.call(self.sock, "GET", "/cases")
        self.assertEqual(st, 200)
        return out["cases"]

    def spooled(self):
        p = os.path.join(self.spool, "spool.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return f.read().splitlines()

    def test_two_then_ten_ticks_one_case(self):
        self.start()
        for n in range(2):
            self.tick("job e2e-log run %d head 3f2a9c%d" % (100 + n, n))
        self.assertEqual([c["signal_count"] for c in self.cases()], [2])
        for n in range(10):
            self.tick("job e2e-log run %d head 3f2a9c%d" % (200 + n, n))
        cs = self.cases()
        self.assertEqual(len(cs), 1, cs)  # no new case per tick
        self.assertEqual(cs[0]["signal_count"], 12)
        self.assertEqual(self.spooled(), [])  # hub up: nothing spooled

    def test_other_subject_is_a_second_case(self):  # control: dedupe is not "merge all"
        self.start()
        self.tick("job e2e-log")
        self.tick("job log-e2e")
        self.assertEqual(len(self.cases()), 2)

    def test_hub_down_ticks_replay_into_one_case(self):
        for n in range(10):  # --retry-s 0: no wait, each tick spools once
            self.assertIn("spooled", self.tick("job e2e-log run %d" % n))
        # #2319: the spool keeps one entry per fingerprint, so ten
        # hub-down ticks of one pain leave one line, not ten.
        self.assertEqual(len(self.spooled()), 1)
        self.start()
        self.tick("job e2e-log run 99")  # a stored raise drains the spool
        self.assertEqual(self.spooled(), [])
        cs = self.cases()
        self.assertEqual(len(cs), 1, cs)
        # #2319: one spooled entry plus the live tick = 2 signals.
        self.assertEqual(cs[0]["signal_count"], 2)

    def sensor_twice(self, name, files, **extra):
        paths = {}
        for var, body in files.items():
            p = paths[var] = os.path.join(self.tmp, var)
            with open(p, "w") as f:
                json.dump(body, f)
        for _ in range(2):
            r = subprocess.run([os.path.join(SENSORS, name), "case-1"], env=self.env(**dict(paths, **extra)),
                               capture_output=True, text=True, timeout=60)
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)  # pain present
        return self.cases()

    def assert_one_case_per_source(self, cs, n_sources):
        self.assertEqual(len({c["fingerprint"] for c in cs}), n_sources, cs)
        self.assertEqual(len(cs), n_sources, cs)
        self.assertEqual([c["signal_count"] for c in cs], [2] * n_sources)

    def test_ci_failing_twice(self):
        self.start()
        runs = [{"name": "e2e-log", "conclusion": "failure", "branch": "main", "event": "push", "createdAt": "2026-12-22T10:00:00Z"}]
        self.assert_one_case_per_source(self.sensor_twice("ci-failing", {"PAIN_CI_RUNS_FILE": runs},
                                                          PAIN_CMD=TOOL, PAIN_RAISE="1"), 1)

    def test_tool_crash_twice(self):
        self.start()
        res = {"tool": "tools/route-prs", "rc": 126, "log": "argument list too long"}
        self.assert_one_case_per_source(self.sensor_twice("tool-crash", {"PAIN_TOOL_RESULT_FILE": res},
                                                          PAIN_CMD=TOOL, PAIN_RAISE="1"), 1)

    def test_state_mismatch_twice(self):
        self.start()
        hub = {"tasks": [{"id": "t1", "state": "claimed", "payload": {"card": 1}}]}
        board = {"task_line": "#1 working",
                 "cards": [{"card": 1, "column": "Now", "labels": [], "status_block": False}]}
        cs = self.sensor_twice("state-mismatch", {"PAIN_HUB_TASKS_FILE": hub, "PAIN_BOARD_FILE": board},
                               PAIN_CMD=TOOL, PAIN_RAISE="1")
        self.assertEqual({c["source"] for c in cs}, {"rca.0024"}, cs)
        self.assert_one_case_per_source(cs, 1)


if __name__ == "__main__":
    unittest.main()
