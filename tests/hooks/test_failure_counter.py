"""Tests for modules/hooks/failure-counter.py (#3016). Run: python3 -I FILE
FC_PATH points at a mutated copy for a mutation check."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
FC = os.environ.get("FC_PATH", os.path.join(ROOT, "modules", "hooks", "failure-counter.py"))
FAKE = """#!/usr/bin/env python3
import json, os, sys
with open(os.environ["FAKE_LOG"], "a") as f:
    f.write(json.dumps(sys.argv[1:]) + "\\n")
"""


class Counter(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.fake = os.path.join(self.d, "fake-raise")
        with open(self.fake, "w") as f:
            f.write(FAKE)
        self.log = os.path.join(self.d, "calls.log")

    def fail(self, tool="Bash", error="boom\nmore", session="s1", interrupt=False, raw=None, fake=None):
        env = {"PATH": os.environ["PATH"], "CLAUDE_ROLE": "worker",
               "FAILURE_COUNTER_DIR": self.d, "FAKE_LOG": self.log,
               "PAIN_RAISE": fake or self.fake}
        stdin = raw if raw is not None else json.dumps(
            {"session_id": session, "tool_name": tool, "error": error,
             "is_interrupt": interrupt, "hook_event_name": "PostToolUseFailure"})
        p = subprocess.run([sys.executable, "-I", FC], input=stdin,
                           capture_output=True, text=True, env=env)
        self.assertEqual(p.returncode, 0)
        return p

    def calls(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log) as f:
            return [json.loads(x) for x in f]

    def test_second_identical_failure_raises_once(self):
        self.fail()
        self.assertEqual(self.calls(), [])
        self.fail(error="boom\nother detail")
        c = self.calls()
        self.assertEqual(len(c), 1)
        self.assertIn("worker", c[0])
        self.assertIn("role=worker tool=Bash error=boom", c[0][-1])

    def test_third_adds_no_call(self):
        for _ in range(4):
            self.fail()
        self.assertEqual(len(self.calls()), 1)

    def test_first_failure_no_call(self):
        self.fail()
        self.assertEqual(self.calls(), [])

    def test_different_failures_no_call(self):
        self.fail(error="a")
        self.fail(error="b")
        self.fail(tool="Edit", error="a")
        self.assertEqual(self.calls(), [])

    def test_sessions_count_apart(self):
        self.fail(session="s1")
        self.fail(session="s2")
        self.assertEqual(self.calls(), [])

    def test_interrupts_skipped(self):
        for _ in range(3):
            self.fail(interrupt=True)
        self.assertEqual(self.calls(), [])

    def test_bad_input_exit_0(self):
        for raw in ("", "not json", "[1]", "{}", '{"tool_name": 5, "error": null}'):
            self.fail(raw=raw)
        self.assertEqual(self.calls(), [])

    def test_missing_pain_raise_exit_0(self):
        self.fail(fake="/nonexistent/x")
        self.fail(fake="/nonexistent/x")


if __name__ == "__main__":
    unittest.main()
