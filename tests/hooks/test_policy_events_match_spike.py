"""Policy events vs the claude -p spike (#2723). Run: python3 -I FILE

Reads the event table of wiki/howto/claude-p-hooks-spike.md. Fails if a
policy row uses an event that is not listed as "fired" there, or if the
howto table is empty (so a reformat cannot pass silently).
"""
import json
import os
import re
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")


def fired_events(text):
    return {m.group(1) for m in re.finditer(
        r"^\|\s*(\w+)\s*\|\s*fired\s*\|\s*$", text, re.M)}


class T(unittest.TestCase):
    def test_parser(self):
        t = "| Event | x |\n|---|---|\n| A | fired |\n| B | no |\n"
        self.assertEqual(fired_events(t), {"A"})

    def test_rows_use_fired_events(self):
        with open(os.path.join(ROOT, "wiki/howto/claude-p-hooks-spike.md")) as f:
            fired = fired_events(f.read())
        self.assertTrue(fired, "no fired events found in the howto")
        with open(os.path.join(ROOT, "modules/hooks/policy.json")) as f:
            pol = json.load(f)
        for role, rows in pol["roles"].items():
            for r in rows:
                self.assertIn(r.get("event"), fired,
                              "%s/%s relies on an event that did not "
                              "fire under claude -p" % (role, r["id"]))


if __name__ == "__main__":
    unittest.main()
