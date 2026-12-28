#!/usr/bin/env python3
"""Tests: follow.py follow, SIGTERM names the read in progress (#3694). Run: python3 -I tests/ingest/test_follow_term.py
Env INGEST_DIR: a mutated copy of modules/ingest."""
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ING = os.environ.get("INGEST_DIR") or os.path.join(HERE, "..", "..", "modules", "ingest")
FOLLOW = os.path.join(ING, "follow.py")
T0 = "2026-12-21T10:00:00Z"


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.bin = os.path.join(self.d, "bin")
        os.mkdir(self.bin)
        self.script("gh", "echo '[]'")  # fake gh: no issues
        self.state = os.path.join(self.d, "state")
        with open(self.state, "w") as f:
            f.write(T0 + "\n")
        self.sock = os.path.join(self.d, "hub.sock")
        self.env = dict(os.environ, PATH=self.bin + ":" + os.environ["PATH"], HUB_AGENT_TOKEN="0a0b0c")

    def script(self, name, body):
        p = os.path.join(self.d, name) if name != "gh" else os.path.join(self.bin, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        return p

    def run_follow(self, board_cmd, term_after=None):
        p = subprocess.Popen([sys.executable, "-I", FOLLOW, "follow", "--socket", self.sock, "--repo", "o/r",
                              "--state-file", self.state, "--board-cmd", board_cmd],
                             env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        t0 = time.monotonic()
        if term_after is not None:
            time.sleep(term_after)
            p.send_signal(signal.SIGTERM)
        out, err = p.communicate(timeout=20)
        return p.returncode, out, err, time.monotonic() - t0

    def state_text(self):
        with open(self.state) as f:
            return f.read()

    def test_term_in_board_read(self):
        slow = self.script("slowboard", "sleep 30")
        rc, out, err, dt = self.run_follow(slow, 1)
        self.assertEqual(rc, 143, err)
        self.assertLess(dt, 5)
        self.assertEqual(err.strip().splitlines(), ["follow: killed by TERM in board cards-json"])
        self.assertEqual(self.state_text(), T0 + "\n")

    def test_term_in_hub_request(self):
        ok = self.script("okboard", "echo '[]'")
        srv = socket.socket(socket.AF_UNIX)
        srv.bind(self.sock)
        srv.listen(5)
        self.addCleanup(srv.close)
        conns = []
        threading.Thread(target=lambda: conns.append(srv.accept()), daemon=True).start()  # never answers
        rc, out, err, dt = self.run_follow(ok, 1.5)
        self.assertEqual(rc, 143, err)
        self.assertLess(dt, 5)
        self.assertEqual(err.strip().splitlines(), ["follow: killed by TERM in hub GET /tasks"])
        self.assertEqual(self.state_text(), T0 + "\n")

    def test_no_term_unchanged(self):
        ok = self.script("okboard", "echo '[]'")
        srv = socket.socket(socket.AF_UNIX)
        srv.bind(self.sock)
        srv.listen(5)
        self.addCleanup(srv.close)

        def serve():
            while True:
                try:
                    c, _ = srv.accept()
                except OSError:
                    return
                c.recv(4096)
                body = b'{"tasks": []}'
                c.sendall(b"HTTP/1.0 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\n\r\n" % len(body) + body)
                c.close()
        threading.Thread(target=serve, daemon=True).start()
        rc, out, err, dt = self.run_follow(ok)
        self.assertEqual((rc, out, err), (0, "catchup pass 1: 0 changed\n", ""))


if __name__ == "__main__":
    unittest.main()
