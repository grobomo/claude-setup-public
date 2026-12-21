#!/usr/bin/env python3
"""Tests for modules/ingest/verify.py and follow.py (#1803). Run: python3 -I tests/ingest/test_verify_follow.py
Uses the hub stub and an in-process board reader (no gh). Env INGEST_DIR: a mutated copy."""
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
ING = os.environ.get("INGEST_DIR") or os.path.join(ROOT, "modules", "ingest")
sys.path.insert(0, ING)
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import follow  # noqa: E402
import hubclient  # noqa: E402
import verify  # noqa: E402

T0 = "2026-12-21T10:00:00Z"


def card(n, labels=("P1",), u="2026-12-21T09:00:00Z", state="open", title=None):
    return follow.card_of({"number": n, "title": title or "card %d" % n, "state": state,
                           "labels": [{"name": x} for x in labels], "updated_at": u,
                           "created_at": "2026-12-20T00:00:00Z", "column": "Queued", "pr": None})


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
        cls.proc.wait()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def setUp(self):
        hubclient.call(self.sock, "POST", "/_test/reset", {})
        self.lines = []

    def verify(self, board, since=None):
        return verify.verify(self.sock, "R", since, reader=lambda r: board, log=self.lines.append)

    def test_clean_import_has_zero_mismatches(self):
        b = [card(1), card(2, ("P0", "manager")), card(3, state="closed")]
        follow.apply(self.sock, b)
        self.assertEqual(self.verify(b), [])
        self.assertIn("board_open=2 hub_open=2 mismatches=0", self.lines)

    def test_seeded_label_drift_is_reported_with_its_field(self):
        follow.apply(self.sock, [card(1, ("P1",))])
        found = self.verify([card(1, ("P1", "blocked"))])
        self.assertEqual(found, [(1, "labels", ["P1", "blocked"], ["P1"])])
        self.assertIn("MISMATCH #1 labels: board=['P1', 'blocked'] hub=['P1']", self.lines)

    def test_missing_either_way_and_title_priority(self):
        follow.apply(self.sock, [card(1), card(2)])
        found = self.verify([card(1, ("P0",), title="new"), card(3)])
        self.assertEqual(sorted((n, k) for n, k, _, _ in found),
                         [(1, "labels"), (1, "priority"), (1, "title"), (2, "present"), (3, "present")])

    def test_changed_since_is_listed_and_reread(self):
        follow.apply(self.sock, [card(1)])
        self.verify([card(1, ("P2",), u="2026-12-21T10:01:00Z")], since=T0)
        self.assertTrue(any(x.startswith("CHANGED-SINCE #1") for x in self.lines), self.lines)

    def test_catchup_uses_updated_at_and_closes(self):
        follow.apply(self.sock, [card(1), card(2)])
        board = [card(1, ("P1", "blocked"), u="2026-12-21T10:02:00Z"), card(2, state="closed", u="2026-12-21T10:03:00Z")]
        self.assertEqual(follow.catchup(self.sock, "R", T0, reader=lambda r, s: board, log=self.lines.append), 2)
        self.assertEqual(self.verify([board[0]]), [])

    def test_catchup_stops_at_five_passes_and_fails_loudly(self):
        tick = iter(range(100))
        churn = lambda r, s: [card(1, ("P1", "x%d" % next(tick)), u="2026-12-21T10:05:00Z")]
        with self.assertRaises(follow.Churn) as e:
            follow.catchup(self.sock, "R", T0, reader=churn, log=self.lines.append)
        self.assertIn("after 5 catch-up passes", str(e.exception))
        self.assertEqual(len(self.lines), 5)

    def test_follow_tick_advances_watermark(self):
        st = os.path.join(self.tmp, "follow.state")
        with open(st, "w") as f:
            f.write(T0 + "\n")
        follow.follow(self.sock, "R", st, reader=lambda r, s: [card(7, u="2026-12-21T11:00:00Z")])
        self.assertEqual(open(st).read().strip(), "2026-12-21T11:00:00Z")
        self.assertEqual(self.verify([card(7, u="2026-12-21T11:00:00Z")]), [])

    def test_units_verify(self):
        if not shutil.which("systemd-analyze"):
            self.skipTest("no systemd-analyze")
        d = tempfile.mkdtemp(dir=self.tmp)
        for u in ("follow.service", "follow.timer"):
            shutil.copy(os.path.join(ROOT, "modules", "ingest", u + ".draft"), os.path.join(d, "board-follow" + u[6:]))
        # --user verify must never see the real runtime dir: it replaces
        # $XDG_RUNTIME_DIR/systemd/private and kills `systemctl --user` (#1814, lesson 41).
        real = os.path.join(os.environ.get("XDG_RUNTIME_DIR", ""), "systemd", "private")
        before = os.stat(real).st_ino if os.path.exists(real) else None
        env = {k: v for k, v in os.environ.items() if k != "DBUS_SESSION_BUS_ADDRESS"}
        env["XDG_RUNTIME_DIR"] = tempfile.mkdtemp(dir=self.tmp)
        r = subprocess.run(["systemd-analyze", "verify", "--man=no", "--user", os.path.join(d, "board-follow.timer"),
                            os.path.join(d, "board-follow.service")], capture_output=True, text=True, env=env)
        self.assertEqual(r.returncode, 0, r.stderr)
        after = os.stat(real).st_ino if os.path.exists(real) else None
        self.assertEqual(before, after, "real user manager socket was replaced")


if __name__ == "__main__":
    unittest.main()
