#!/usr/bin/env python3
"""Tests for modules/ingest/import_board.py (#1797). Run: python3 -I tests/ingest/test_import_board.py
Plays the fixture board export into the hub stub. Env INGEST_DIR: use a mutated copy of modules/ingest."""
import json
import os
import shutil
import socket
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
FIX = os.path.join(HERE, "fixtures", "board-export.json")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import hubclient  # noqa: E402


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

    @classmethod
    def tearDownClass(cls):
        cls.proc.kill()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        hubclient.call(self.sock, "POST", "/_test/reset", {})

    def run_import(self, export=FIX):
        return subprocess.run([sys.executable, "-I", os.path.join(ING, "import_board.py"),
                               "--socket", self.sock, "--export", export], capture_output=True, text=True)

    def tasks(self):
        st, out = hubclient.call(self.sock, "GET", "/tasks")
        self.assertEqual(st, 200)
        return {t["payload"]["board_card"]: t for t in out["tasks"]}

    def test_import_maps_cards_and_report_is_clean(self):
        r = self.run_import()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("imported=3 cards=3 differences=0", r.stdout)
        t = self.tasks()
        self.assertEqual(t[101]["state"], "ready")
        self.assertEqual(t[102]["state"], "done")
        self.assertEqual(t[101]["payload"]["priority"], "high")
        self.assertEqual(t[101]["payload"]["deadline"], "2026-12-31")
        self.assertEqual(t[101]["payload"]["links"], ["#102", "#103"])

    def test_second_run_creates_nothing(self):
        self.run_import()
        before = self.tasks()
        r = self.run_import()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("imported=0 cards=3 differences=0", r.stdout)
        self.assertEqual(self.tasks(), before)

    def test_every_imported_task_is_held(self):  # #1943
        self.run_import()
        self.assertEqual({n: t.get("hold") for n, t in self.tasks().items()},
                         {101: "imported", 102: "imported", 103: "imported"})

    def test_second_run_does_not_rehold_a_cleared_task(self):  # #1943
        self.run_import()
        tid = self.tasks()[101]["id"]
        st, out = hubclient.call(self.sock, "POST", "/tasks/%s/hold" % tid, {})
        self.assertEqual(st, 200)
        r = self.run_import()
        self.assertIn("imported=0 cards=3 differences=0", r.stdout)
        self.assertNotIn("hold", self.tasks()[101])
        self.assertEqual(self.tasks()[102]["hold"], "imported")

    def test_report_shows_a_difference(self):
        self.run_import()
        d = json.load(open(FIX))
        d["cards"][0]["priority"] = "low"
        p = os.path.join(self.tmp, "changed.json")
        json.dump(d, open(p, "w"))
        r = self.run_import(p)
        self.assertEqual(r.returncode, 1)
        self.assertIn("DIFF #101: priority", r.stdout)

    def test_unknown_state_is_refused(self):
        p = os.path.join(self.tmp, "bad.json")
        json.dump({"cards": [{"number": 1, "title": "x", "state": "weird"}]}, open(p, "w"))
        r = self.run_import(p)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.tasks(), {})


if __name__ == "__main__":
    unittest.main()
