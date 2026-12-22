"""Tests for modules/phase5/pending_moves.py and its export (#2168).
Run: python3 -I tests/phase5/test_pending_moves.py"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "phase5"))
import events_export as x  # noqa: E402
import pending_moves as pm  # noqa: E402

P = "Pending approval"


def snap(*cards):
    return "".join("#%d [%s] t {claude}\n" % c for c in cards)


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.log = os.path.join(self.d, "pending-moves.jsonl")

    def lines(self):
        return open(self.log).read().splitlines() if os.path.exists(self.log) else []

    def ev(self):
        return [(e["type"], e["at"], e["data"]["item"]) for e in x.from_pending_moves(self.lines())]

    def test_enter_leave_still_waiting_skip(self):
        pm.log_moves(snap((1, "Now"), (2, P)), snap((1, P), (2, P), (3, "Now")), self.log, 100)
        self.assertEqual(self.ev(), [("user_wait", 100, "p1-100")])  # 2 still waits; 3 skips
        pm.log_moves(snap((1, P), (2, P)), snap((2, P)), self.log, 160)
        self.assertEqual(self.ev(), [("user_wait", 100, "p1-100"), ("user_done", 160, "p1-100")])

    def test_reenter_gets_new_key(self):
        for old, new, t in ((snap(), snap((1, P)), 10), (snap((1, P)), snap(), 20),
                            (snap(), snap((1, P)), 30)):
            pm.log_moves(old, new, self.log, t)
        self.assertEqual(self.ev(), [("user_wait", 10, "p1-10"), ("user_done", 20, "p1-10"),
                                     ("user_wait", 30, "p1-30")])

    def test_no_change_writes_nothing(self):
        self.assertEqual(pm.log_moves(snap((2, P)), snap((2, P)), self.log, 5), 0)
        self.assertFalse(os.path.exists(self.log))

    def test_bad_path_never_raises(self):
        self.assertEqual(pm.log_moves("", snap((1, P)), "/nonexistent/dir/x", 5), 0)

    def test_export_tool_reads_moves(self):
        pm.log_moves(snap(), snap((7, P)), self.log, 1700000000)
        pm.log_moves(snap((7, P)), snap(), self.log, 1700000600)
        j = os.path.join(self.d, "j.json")
        json.dump({"entries": []}, open(j, "w"))
        out = os.path.join(self.d, "out.jsonl")
        r = subprocess.run([os.path.join(ROOT, "tools", "phase5-export-events"), "--journal", j,
                            "--log", os.path.join(self.d, "none"), "--db", os.path.join(self.d, "n.db"),
                            "--moves", self.log, "--out", out], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        got = [json.loads(l) for l in open(out)]
        self.assertEqual([(e["type"], e["at"]) for e in got],
                         [("user_wait", 1700000000), ("user_done", 1700000600)])

    def test_board_snapshot_set_logs(self):
        sn = os.path.join(self.d, "board-snapshot.txt")
        open(sn, "w").write(snap((9, "Now")))
        code = ("import runpy,sys;sys.argv=['board'];"
                "g=runpy.run_path(sys.argv[0] if False else %r);"
                "g['snapshot_set'](9,%r,'t')" % (os.path.join(ROOT, "tools", "board"), P))
        r = subprocess.run(["python3", "-c", code], capture_output=True, text=True,
                           env=dict(os.environ, BOARD_SNAPSHOT=sn))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual([json.loads(l)["move"] for l in self.lines()], ["enter"])


if __name__ == "__main__":
    unittest.main()
