"""pain-standin starts at the newest event unless --after is given (#2359).
Run: python3 -I tests/runner/test_pain_standin_start.py
Real hub stub on a temp socket with 500 old case events."""
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
os.environ["HUB_AGENT_TOKEN"] = "pain-standin"  # test-mode hub: the token names the agent (#2649)

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
STANDIN = os.path.join(REPO, "modules", "runner", "pain-standin")
STUB = os.path.join(REPO, "modules", "hub", "stub", "hub-stub.py")
sys.path.insert(0, os.path.join(REPO, "modules", "runner"))
import heartbeat  # noqa: E402


class Start(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.sock = os.path.join(self.tmp, "hub.sock")
        self.spool = os.path.join(self.tmp, "spool")
        env = {k: v for k, v in os.environ.items() if k != "HUB_CLOCK_FILE"}
        self.stub = subprocess.Popen([sys.executable, "-I", STUB, "--socket", self.sock, "--test-mode"], env=env)
        for _ in range(100):
            s = socket.socket(socket.AF_UNIX)
            try:
                s.connect(self.sock)
                break
            except OSError:
                threading.Event().wait(0.1)
            finally:
                s.close()
        for i in range(500):
            self.pain("old%d" % i)

    def tearDown(self):
        self.stub.kill()
        self.stub.wait()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def pain(self, name):
        st, _ = heartbeat.call(self.sock, "POST", "/pain", {"kind": "k", "text": name, "fingerprint": name}, "pain-standin")
        self.assertEqual(st, 201)

    def spool_lines(self):
        return open(self.spool).read().splitlines() if os.path.exists(self.spool) else []

    def run_once(self, *extra):
        subprocess.run([sys.executable, "-I", STANDIN, "--sock", self.sock, "--spool", self.spool, "--once"] + list(extra), check=True)
        return self.spool_lines()

    def test_default_once_skips_old_events(self):
        self.assertEqual(self.run_once(), [])

    def test_default_follow_writes_only_new_event(self):
        p = subprocess.Popen([sys.executable, "-I", STANDIN, "--sock", self.sock, "--spool", self.spool])
        try:
            end = time.time() + 20
            n = 0
            # The start id is taken a moment after launch: post new events until one is followed.
            while time.time() < end and not self.spool_lines():
                self.pain("new%d" % n)
                n += 1
                time.sleep(0.3)
        finally:
            p.kill()
            p.wait()
        lines = self.spool_lines()
        self.assertTrue(lines, "no spool line for a new event")
        self.assertFalse([ln for ln in lines if " old" in ln], "old events were replayed")
        self.assertTrue(all(" new" in ln for ln in lines), lines)

    def test_after_zero_reads_from_start(self):
        lines = self.run_once("--after", "0")  # one poll: the hub's default page is 100 events
        self.assertEqual(len(lines), 100)
        self.assertTrue(lines[0].startswith("1 "), lines[0])

    def test_after_n_wins(self):
        self.assertEqual(len(self.run_once("--after", "498")), 2)


if __name__ == "__main__":
    unittest.main()
