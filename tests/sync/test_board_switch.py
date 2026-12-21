#!/usr/bin/env python3
"""Tests for the board switch guard in tools/board and tools/doing (#1835).
Run: python3 -I tests/sync/test_board_switch.py
Fake gh logs every call: a column or label write shows as a logged call."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BOARD = os.environ.get("BOARD_TOOL") or os.path.join(ROOT, "tools", "board")
DOING = os.path.join(ROOT, "tools", "doing")


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.st = os.path.join(self.d, "st")
        os.makedirs(os.path.join(self.st, "cutover"))
        self.calls = os.path.join(self.d, "calls")
        gh = os.path.join(self.d, "gh")
        with open(gh, "w") as f:
            f.write('#!/bin/sh\necho "$*" >> %s\nexit 1\n' % self.calls)
        os.chmod(gh, 0o755)
        with open(os.path.join(self.d, "board.env"), "w") as f:
            f.write("REPO=o/r\n")
        self.env = {k: v for k, v in os.environ.items() if k != "BREAK_GLASS"}
        self.env.update(GH=gh, BOARD_CONFIG=os.path.join(self.d, "board.env"),
                        CUTOVER_STATE=self.st, STATE=os.path.join(self.d, "s.json"),
                        BOARD_SEEN=os.path.join(self.d, "seen"),
                        BOARD_SNAPSHOT=os.path.join(self.d, "snap"),
                        BOARD_QA=os.path.join(self.d, "qa"), CLAUDE_AGENT="claude")

    def word(self, w):
        with open(os.path.join(self.st, "cutover", "board"), "w") as f:
            f.write(w + "\n")

    def run_cmd(self, cmd, **env):
        return subprocess.run(cmd, env=dict(self.env, **env), capture_output=True,
                              text=True, timeout=60)

    def board(self, args, **env):
        return self.run_cmd([sys.executable, "-I", BOARD] + args, **env)

    def ncalls(self):
        return len(open(self.calls).read().split("\n")) - 1 if os.path.exists(self.calls) else 0

    def log(self):
        p = os.path.join(self.st, "cutover", "guard.log")
        return open(p).read() if os.path.exists(p) else ""

    def test_new_skips_and_logs(self):
        self.word("new")
        for args in (["move", "5", "Done"], ["block", "5", "6"], ["sync-now"]):
            r = self.board(args)
            self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.ncalls(), 0)
        self.assertEqual(self.log().count("skipped"), 3)

    def test_break_glass_writes_and_logs(self):
        self.word("new")
        self.board(["move", "5", "Done"], BREAK_GLASS="1")
        self.assertGreater(self.ncalls(), 0)
        self.assertIn("break-glass", self.log())

    def test_old_and_shadow_unchanged(self):
        for w in ("old", "shadow", None):
            if w:
                self.word(w)
            self.board(["move", "5", "Done"])
            self.assertGreater(self.ncalls(), 0)
            self.assertEqual(self.log(), "")
            os.remove(self.calls)

    def test_doing_skips_sync_on_new(self):
        self.word("new")
        fb = os.path.join(self.d, "fakeboard")
        with open(fb, "w") as f:
            f.write('#!/bin/sh\necho "$*" >> %s.calls\nexit 0\n' % fb)
        os.chmod(fb, 0o755)
        env = dict(BOARD_CMD=fb, HOME=self.d, STATE_DIR=self.d)
        self.run_cmd([DOING, "#5 self review"], **env)
        called = os.path.exists(fb + ".calls") and "sync-now" in open(fb + ".calls").read()
        self.assertFalse(called)
        self.assertIn("tools/doing sync-now skipped", self.log())
        self.run_cmd([DOING, "#5 self review"], BREAK_GLASS="1", **env)
        self.assertIn("sync-now", open(fb + ".calls").read())
        self.assertIn("tools/doing sync-now break-glass", self.log())


if __name__ == "__main__":
    unittest.main()
