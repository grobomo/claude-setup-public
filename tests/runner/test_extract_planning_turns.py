"""Tests for modules/runner/extract-planning-turns (card NK of #1728, #3347).
Run: python3 -I tests/runner/test_extract_planning_turns.py"""
import os
import subprocess
import sys
import tempfile
import unittest

T = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.environ.get("EXTRACT_PLANNING_TURNS", os.path.join(T, "..", "..", "modules", "runner", "extract-planning-turns"))
FIX = os.path.join(T, "fixtures", "planning-turns.jsonl")


def run(*files, deny="ZZDENY"):
    env = dict(os.environ, PII_DENYLIST=deny)
    p = subprocess.run([sys.executable, "-I", SCRIPT, *files], capture_output=True, text=True, env=env)
    return p.returncode, p.stdout


class T_(unittest.TestCase):
    def test_two_blocks_in_order(self):
        rc, out = run(FIX)
        self.assertEqual(rc, 0)
        self.assertEqual(out.count("== planning-turns.jsonl:"), 2)
        i1, i2 = out.index("Plan: card 1"), out.index("Plan: card 2")
        self.assertLess(out.index("- Read wiki/a.md"), out.index("- Bash grep"))
        self.assertLess(out.index("- Bash grep"), i1)
        self.assertLess(i1, out.index("- Bash tools/secretary say --file"))
        self.assertLess(out.index("- Bash tools/secretary say --file"), i2)

    def test_non_plan_say_is_not_a_block(self):
        _, out = run(FIX)
        self.assertNotIn("say 'hello'", out)

    def test_user_message_resets_but_tool_result_does_not(self):
        _, out = run(FIX)
        self.assertIn("- Read wiki/a.md", out)  # tool_result between did not reset

    def test_denied_word_dropped(self):
        _, out = run(FIX)
        self.assertNotIn("ZZDENY", out)
        self.assertIn("[dropped: private data]", out)

    def test_bad_json_counted_rc0(self):
        rc, out = run(FIX)
        self.assertEqual(rc, 0)
        self.assertIn("bad JSON lines: 1 (planning-turns.jsonl: lines 8)", out)

    def test_long_command_cut_to_200(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "s.jsonl")
            cmd = "echo " + "a" * 300
            import json
            rows = [{"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Bash", "input": {"command": cmd}}]}},
                    {"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Write", "input": {"file_path": "p", "content": "Plan: card 9"}}]}}]
            open(p, "w").write("\n".join(json.dumps(r) for r in rows))
            _, out = run(p)
            self.assertIn("- Bash " + cmd[:200] + "\n", out)


if __name__ == "__main__":
    unittest.main()
