"""The planner brief tells the planner a delegate row's dl- key is the step (#3785).
Run: python3 -I tests/runner/test_planner_brief_delegate_key.py
BRIEF_PATH overrides the file (used by the mutation check)."""
import os
import unittest

P = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "runner", "planner-brief.md")


class T(unittest.TestCase):
    def test_rule_present(self):
        text = open(os.environ.get("BRIEF_PATH", P)).read()
        line = [l for l in text.splitlines() if "delegate feed row" in l]
        self.assertEqual(len(line), 1, "rule line missing")
        for w in ("kind delegate", "dl- plus 8 hex", "as its step", "never a new short name"):
            self.assertIn(w, line[0])


if __name__ == "__main__":
    unittest.main()
