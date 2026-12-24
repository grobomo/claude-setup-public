"""Tests for modules/hooks/bell.py and context-size.py (#1777). Run: python3 -I FILE
BELL_PATH points at a mutated copy for a mutation check."""
import json
import os
import subprocess
import sys
import shutil
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
HOOKS = os.path.join(ROOT, "modules", "hooks")
BELL = os.environ.get("BELL_PATH", os.path.join(HOOKS, "bell.py"))
CTX = os.environ.get("CTX_PATH", os.path.join(HOOKS, "context-size.py"))


def run(script, stdin="{}", env=None):
    e = {"PATH": os.environ["PATH"]}
    e.update(env or {})
    p = subprocess.run([sys.executable, "-I", script], input=stdin,
                       capture_output=True, text=True, env=e)
    return p.returncode, p.stdout


def put(path, obj):
    with open(path, "w") as f:
        json.dump(obj, f)


class Bell(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)

    def call(self):
        return run(BELL, env={"RUN_DIR": self.d})

    def test_quiet_when_nothing_new(self):
        put(os.path.join(self.d, "bell.json"), {"bell": 0, "messages": 0})
        self.assertEqual(self.call(), (0, ""))

    def test_one_line_once_per_bell(self):
        put(os.path.join(self.d, "bell.json"), {"bell": 5, "messages": 0})
        rc, out = self.call()
        self.assertEqual(rc, 0)
        self.assertEqual(len(out.strip().splitlines()), 1)
        ctx = json.loads(out)["hookSpecificOutput"]
        self.assertEqual(ctx["hookEventName"], "PostToolUse")
        self.assertIn("BELL:", ctx["additionalContext"])
        for _ in range(3):
            self.assertEqual(self.call(), (0, ""))

    def test_next_bell_prints_again_and_messages_count(self):
        b = os.path.join(self.d, "bell.json")
        put(b, {"bell": 5, "messages": 0})
        self.call()
        put(b, {"bell": 9, "messages": 2})
        rc, out = self.call()
        self.assertIn("event 9", out)
        self.assertIn("2 new message", out)
        self.assertEqual(self.call(), (0, ""))

    def test_problems_are_silent_and_never_block(self):
        self.assertEqual(self.call(), (0, ""))  # no bell.json
        with open(os.path.join(self.d, "bell.json"), "w") as f:
            f.write("{bad")
        self.assertEqual(self.call(), (0, ""))
        self.assertEqual(run(BELL), (0, ""))  # no RUN_DIR


class Context(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.tr = os.path.join(self.d, "t.jsonl")

    def transcript(self, *usages):
        with open(self.tr, "w") as f:
            f.write(json.dumps({"type": "user", "message": {"content": "x"}}) + "\n")
            f.write("not json\n")
            for u in usages:
                f.write(json.dumps({"type": "assistant", "message": {"usage": u}}) + "\n")

    def call(self, limit=None):
        env = {"RUN_DIR": self.d, "CONTEXT_WARN": "10000000"}  # warn step: test_context_size_warn.py (#2784)
        if limit:
            env["CONTEXT_LIMIT"] = str(limit)
        return run(CTX, json.dumps({"transcript_path": self.tr}), env)

    def test_below_threshold_is_quiet(self):
        self.transcript({"input_tokens": 10, "cache_read_input_tokens": 60000,
                         "cache_creation_input_tokens": 9989})
        self.assertEqual(self.call(), (0, ""))

    def test_fires_at_threshold_using_last_message_and_all_three_counts(self):
        self.transcript({"input_tokens": 900000}, {"input_tokens": 10,
                        "cache_read_input_tokens": 60000, "cache_creation_input_tokens": 10000})
        rc, out = self.call()
        self.assertEqual(rc, 0)
        j = json.loads(out)
        self.assertIs(j["continue"], False)
        self.assertIn("handoff", j["stopReason"])

    def test_limit_is_configurable(self):
        self.transcript({"input_tokens": 500})
        self.assertIn("continue", self.call(limit=500)[1])
        self.assertEqual(self.call(limit=501), (0, ""))

    def test_missing_transcript_is_logged_not_fatal(self):
        self.assertEqual(self.call(), (0, ""))
        with open(os.path.join(self.d, "context-size.log")) as f:
            self.assertIn("no usable transcript", f.read())

    def test_bad_input_never_blocks(self):
        self.assertEqual(run(CTX, "{bad", {"RUN_DIR": self.d}), (0, ""))


if __name__ == "__main__":
    unittest.main()
