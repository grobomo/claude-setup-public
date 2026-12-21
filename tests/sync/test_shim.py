#!/usr/bin/env python3
"""Tests for modules/sync/shim.py (#1809). Run: python3 -I tests/sync/test_shim.py
Env SHIM_DIR: use a mutated copy of modules/sync."""
import os
import shutil
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.environ.get("SHIM_DIR") or os.path.join(ROOT, "modules", "sync"))
import shim  # noqa: E402

TASKS = {"t1": {"payload": {"card": 7}}, "t2": {"payload": {"card": 8, "verify": True}},
         "t3": {"payload": {}}}


def ev(i, typ, tid):
    return {"id": i, "type": typ, "data": {"task_id": tid}}


class T(unittest.TestCase):
    def setUp(self):
        self.st = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.st, True)
        self.calls = []
        self.new = True

    def run_events(self, events):
        def mv(c, col):
            self.calls.append((c, col))
            return True
        return shim.process(events, TASKS.get, mv, lambda p: self.new and p == "builds", self.st)

    def test_one_move_per_state_change(self):
        n = self.run_events([ev(1, "task.created", "t1"), ev(2, "task.claimed", "t1"),
                             ev(3, "task.completed", "t1"), ev(4, "task.completed", "t2")])
        self.assertEqual(n, 4)
        self.assertEqual(self.calls, [(7, "Queued"), (7, "Now"), (7, "Done"), (8, "Verify")])

    def test_not_new_moves_nothing(self):
        self.new = False
        self.assertEqual(self.run_events([ev(1, "task.created", "t1")]), 0)
        self.assertEqual(self.calls, [])
        self.assertEqual(shim.recorded_moves(self.st), {})

    def test_replay_moves_nothing(self):
        evs = [ev(1, "task.created", "t1"), ev(2, "task.claimed", "t1")]
        self.run_events(evs)
        self.assertEqual(self.run_events(evs), 0)
        self.assertEqual(len(self.calls), 2)

    def test_recorded_move_stops_loop(self):
        # fresh event id, same column as the recorded move: no second call
        self.run_events([ev(1, "task.claimed", "t1")])
        self.assertEqual(self.run_events([ev(2, "task.claimed", "t1")]), 0)
        self.assertEqual(shim.recorded_moves(self.st), {"7": "Now"})

    def test_other_events_and_no_card_ignored(self):
        self.run_events([ev(1, "lease.heartbeat", "t1"), ev(2, "task.created", "t3"),
                         ev(3, "task.created", "nope")])
        self.assertEqual(self.calls, [])

    def test_failed_move_not_recorded(self):
        shim.process([ev(1, "task.created", "t1")], TASKS.get, lambda c, col: False,
                     lambda p: True, self.st)
        self.assertEqual(shim.recorded_moves(self.st), {})

    def test_board_move_runs_tool(self):
        fake = os.path.join(self.st, "board")
        log = os.path.join(self.st, "log")
        with open(fake, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> %s\n' % log)
        os.chmod(fake, 0o755)
        self.assertTrue(shim.board_move(fake, 7, "Done"))
        self.assertEqual(open(log).read().strip(), "move 7 Done")


if __name__ == "__main__":
    unittest.main()
