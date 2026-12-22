"""Tests for tools/count-transcript-friction (#2224).
Run: python3 -I tests/test_count_transcript_friction.py
Fixtures are made here; no real transcripts in the repo.
"""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "tools", "count-transcript-friction")


def res(is_error=False, text="ok", as_list=False):
    c = [{"type": "text", "text": text}] if as_list else text
    return json.dumps({"type": "user", "message": {"role": "user", "content": [
        {"type": "tool_result", "tool_use_id": "x", "is_error": is_error,
         "content": c}]}})


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        os.makedirs(os.path.join(self.d.name, "proj"))

    def tearDown(self):
        self.d.cleanup()

    def write(self, name, lines):
        with open(os.path.join(self.d.name, "proj", name + ".jsonl"), "w") as f:
            f.write("\n".join(lines) + "\n")

    def run_tool(self, *args, env=None):
        p = subprocess.run([sys.executable, "-I", TOOL, "--dir", self.d.name] + list(args),
                           capture_output=True, text=True, env=env, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)
        return p.stdout

    def sessions(self):
        rows = [json.loads(l) for l in self.run_tool("--json").splitlines()]
        return {r["session"]: r for r in rows}

    def test_a_clean(self):
        self.write("a", [res(), res(), res()])
        s = self.sessions()["a"]
        self.assertEqual((s["results"], s["errors"], s["blocks"], s["streaks"],
                          s["longest"]), (3, 0, 0, 0, 0))

    def test_b_three_kinds(self):
        self.write("b", [
            res(True, "PreToolUse:Bash hook error: no sudo"),
            res(True, "claim refused by claim-gate", as_list=True),
            res(True, "<tool_use_error>Blocked: sleep 30</tool_use_error>"),
            res(True, "exit code 1"),
        ])
        s = self.sessions()["b"]
        self.assertEqual(s["blocks"], 3)
        self.assertEqual(s["kinds"], {"hook": 1, "gate": 1, "harness": 1})
        self.assertEqual(s["errors"], 4)
        self.assertTrue(all(len(r) <= 60 for _, r in s["reasons"]))

    def test_c_streak(self):
        self.write("c", [res(True, "exit 1"), res(True, "exit 2"), res()])
        s = self.sessions()["c"]
        self.assertEqual((s["streaks"], s["longest"], s["blocks"]), (1, 2, 0))

    def test_d_broken_line(self):
        self.write("d", ["{not json", res(), "", res(True, "x")])
        s = self.sessions()["d"]
        self.assertEqual((s["results"], s["errors"]), (2, 1))

    def test_table_width_and_total(self):
        self.write("b", [res(True, "hook error: " + "y" * 200), res()])
        out = self.run_tool()
        self.assertIn("TOTAL", out)
        self.assertEqual([l for l in out.splitlines() if len(l) > 38], [])
        self.assertNotIn("y" * 60, out)

    def raise_count(self, nblocks):
        log = os.path.join(self.d.name, "calls")
        fake = os.path.join(self.d.name, "fake-pain")
        with open(fake, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> %s\n' % log)
        os.chmod(fake, 0o755)
        env = dict(os.environ, PAIN_CMD=fake)
        # 5 blocks in a row is also a run of 5: split them with successes
        self.write("e", sum(([res(True, "hook error: no"), res()]
                             for _ in range(nblocks)), []))
        out = self.run_tool("--raise", env=env)
        calls = open(log).read().splitlines() if os.path.exists(log) else []
        return out, calls

    def test_e_raise_at_5(self):
        out, calls = self.raise_count(5)
        self.assertEqual(len(calls), 1, calls)
        self.assertIn("--kind hook-blocks --source friction --subject e", calls[0])
        self.assertIn("raised hook-blocks e", out)

    def test_e_no_raise_at_4(self):
        _, calls = self.raise_count(4)
        self.assertEqual(calls, [])

    def test_hours_filter(self):
        self.write("old", [res()])
        p = os.path.join(self.d.name, "proj", "old.jsonl")
        os.utime(p, (1, 1))
        self.assertNotIn("old", self.sessions())


if __name__ == "__main__":
    unittest.main()
