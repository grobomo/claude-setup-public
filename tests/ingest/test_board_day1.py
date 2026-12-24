#!/usr/bin/env python3
"""Tests for modules/ingest/board_day1.py (#2681). Run: python3 -I tests/ingest/test_board_day1.py
Runs the tool as a process against the hub stub, with a fake gh and a fake board on PATH.
Env INGEST_DIR: use a mutated copy of modules/ingest."""
import json
import os
import re
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import unittest
import warnings

warnings.simplefilter("ignore")
os.environ["HUB_AGENT_TOKEN"] = "0a0b0c"  # the account token the clients send (#2686)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
ING = os.environ.get("INGEST_DIR") or os.path.join(ROOT, "modules", "ingest")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import hubclient  # noqa: E402

FAKE_GH = """#!/usr/bin/env python3
import json, os, sys
open(os.environ["FAKE_GH_LOG"], "a").write(" ".join(sys.argv[1:]) + "\\n")
print(open(os.environ["FAKE_ISSUES"]).read())
"""
FAKE_BOARD = """#!/usr/bin/env python3
import json, os, sys
d = os.environ["FAKE_DIR"]
n = int(open(d + "/board-calls").read() or 0) + 1 if os.path.exists(d + "/board-calls") else 1
open(d + "/board-calls", "w").write(str(n))
flip = int(os.environ.get("FAKE_BOARD_FLIP_AT", "0"))
col = "Parked" if flip and n >= flip else "Queued"
print(json.dumps([{"number": 1, "status": col}, {"number": 2, "status": "Verify"}]))
"""


def issue(n, labels, u="2026-12-21T09:00:00Z"):
    return {"number": n, "title": "card %d" % n, "state": "open", "updated_at": u,
            "created_at": "2026-12-20T00:00:00Z", "labels": [{"name": x} for x in labels]}


class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.sock = os.path.join(cls.tmp, "hub.sock")
        cls.proc = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                                     "--socket", cls.sock, "--test-mode"])
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(cls.sock)
                s.close()
                break
            except OSError:
                threading.Event().wait(0.1)
        cls.bin = os.path.join(cls.tmp, "bin")
        os.makedirs(cls.bin)
        for name, text in (("gh", FAKE_GH), ("board", FAKE_BOARD)):
            p = os.path.join(cls.bin, name)
            with open(p, "w") as f:
                f.write(text)
            os.chmod(p, 0o755)

    @classmethod
    def tearDownClass(cls):
        cls.proc.kill()
        cls.proc.wait()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        hubclient.call(self.sock, "POST", "/_test/reset", {})
        self.d = tempfile.mkdtemp(dir=self.tmp)
        self.state = os.path.join(self.d, "state", "board-follow.since")
        self.log = os.path.join(self.d, "gh.log")
        self.issues = os.path.join(self.d, "issues.json")
        with open(self.issues, "w") as f:
            json.dump([issue(1, ["P1", "worker-ok"]), issue(2, ["P0", "manager"])], f)

    def run_tool(self, *extra, flip=0):
        env = {"PATH": self.bin + ":/usr/bin:/bin", "FAKE_GH_LOG": self.log, "FAKE_ISSUES": self.issues,
               "FAKE_DIR": self.d, "FAKE_BOARD_FLIP_AT": str(flip), "HOME": self.d,
               "HUB_AGENT_TOKEN": "0a0b0c"}
        return subprocess.run([sys.executable, "-I", os.path.join(ING, "board_day1.py"), "--socket", self.sock,
                               "--repo", "R", "--board-cmd", os.path.join(self.bin, "board"),
                               "--state-file", self.state] + list(extra), capture_output=True, text=True, env=env)

    def tasks(self):
        return hubclient.call(self.sock, "GET", "/tasks")[1]["tasks"]

    def mode(self, p):
        return stat.S_IMODE(os.stat(p).st_mode)

    def test_clean_run_writes_t0(self):
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        t0 = open(self.state).read().strip()
        self.assertRegex(t0, r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$")
        self.assertIn("T0=" + t0, r.stdout)
        self.assertEqual(self.mode(self.state), 0o600)
        self.assertEqual(self.mode(os.path.dirname(self.state)), 0o700)
        self.assertEqual(self.mode(os.path.join(os.path.dirname(self.state), "board-export.json")), 0o600)
        self.assertFalse(os.path.exists(self.state + ".tmp"))
        ts = self.tasks()
        self.assertEqual(sorted(t["payload"]["board_card"] for t in ts), [1, 2])
        self.assertEqual({t.get("hold") for t in ts}, {"imported"})

    def test_reads_only(self):
        self.run_tool()
        for line in open(self.log).read().splitlines():
            self.assertTrue(line.startswith("api repos/R/issues?"), line)
            self.assertNotRegex(line, r"-X|--method|-f |-F ")

    def test_verify_mismatch_gives_no_state_file_and_exit_1(self):
        r = self.run_tool(flip=3)  # the column of card 1 changes before the verify read
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn("MISMATCH #1 column", r.stdout)
        self.assertFalse(os.path.exists(self.state))

    def test_existing_state_file_is_kept(self):
        os.makedirs(os.path.dirname(self.state))
        with open(self.state, "w") as f:
            f.write("2026-01-01T00:00:00Z\n")
        r = self.run_tool()
        self.assertEqual(r.returncode, 1)
        self.assertIn("exists", r.stdout)
        self.assertEqual(open(self.state).read(), "2026-01-01T00:00:00Z\n")
        self.assertEqual(self.tasks(), [])
        self.assertFalse(os.path.exists(self.log))

    def test_two_runs_add_no_hub_tasks(self):
        self.assertEqual(self.run_tool().returncode, 0)
        n = len(self.tasks())
        os.remove(self.state)
        r = self.run_tool()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("0 tasks created", r.stdout)
        self.assertEqual(len(self.tasks()), n)

    def test_dry_run_writes_nothing(self):
        r = self.run_tool("--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertRegex(r.stdout, r"open_cards=2 columns: Queued=1 Verify=1")
        self.assertEqual(os.listdir(self.d).count("state"), 0)
        self.assertEqual(self.tasks(), [])


if __name__ == "__main__":
    unittest.main()
