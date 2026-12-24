"""Tests for the warn step of modules/hooks/context-size.py (#2784).
Run: python3 -I FILE. CTX_PATH points at a mutated copy."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
CTX = os.environ.get("CTX_PATH", os.path.join(ROOT, "modules", "hooks", "context-size.py"))


class Warn(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.tr = os.path.join(self.d, "t.jsonl")

    def call(self, tokens, env=None, path=None):
        if tokens is not None:
            with open(self.tr, "w") as f:
                f.write(json.dumps({"type": "assistant", "message": {"usage": {
                    "input_tokens": tokens, "cache_read_input_tokens": 0,
                    "cache_creation_input_tokens": 0}}}) + "\n")
        e = {"PATH": os.environ["PATH"], "RUN_DIR": self.d}
        e.update(env or {})
        p = subprocess.run([sys.executable, "-I", CTX], capture_output=True,
                           text=True, env=e,
                           input=json.dumps({"transcript_path": path or self.tr}))
        self.assertEqual(p.returncode, 0)
        return p.stdout

    def log(self):
        with open(os.path.join(self.d, "context-size.log")) as f:
            return f.read()

    def test_under_warn_silent(self):
        self.assertEqual(self.call(54999), "")

    def test_warn_once(self):
        out = json.loads(self.call(60000))
        h = out["hookSpecificOutput"]
        self.assertEqual(h["hookEventName"], "PostToolUse")
        self.assertIn("handoff", h["additionalContext"])
        self.assertNotIn("continue", out)
        self.assertIn("warn", self.log())
        self.assertEqual(self.call(62000), "")
        self.assertEqual(self.call(65000), "")

    def test_stop_at_limit(self):
        out = json.loads(self.call(70000))
        self.assertIs(out["continue"], False)

    def test_stop_after_warning(self):
        self.call(60000)
        self.assertIs(json.loads(self.call(75000))["continue"], False)

    def test_env_override(self):
        self.assertEqual(self.call(1500, {"CONTEXT_WARN": "2000"}), "")
        self.assertIn("hookSpecificOutput",
                      json.loads(self.call(2500, {"CONTEXT_WARN": "2000"})))

    def test_missing_transcript_silent(self):
        self.assertEqual(self.call(None, path=os.path.join(self.d, "none")), "")

    def test_no_run_dir_no_warning(self):
        self.call(1)
        with open(self.tr, "w") as f:
            f.write(json.dumps({"type": "assistant", "message": {"usage": {
                "input_tokens": 60000}}}) + "\n")
        p = subprocess.run([sys.executable, "-I", CTX], capture_output=True,
                           text=True, env={"PATH": os.environ["PATH"]},
                           input=json.dumps({"transcript_path": self.tr}))
        self.assertEqual(p.stdout, "")


if __name__ == "__main__":
    unittest.main()
