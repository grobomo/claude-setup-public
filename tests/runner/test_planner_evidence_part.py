"""Tests for evidence_part in modules/runner/start-planner-run (#3360,
part of #1728). Run: python3 -I tests/runner/test_planner_evidence_part.py
The Evidence entry must be only the kept path: a trailing note reads as
more entries and the claim gate (#1607) refuses the post."""
import os
import sys
import tempfile
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
import claim_gate  # noqa: E402

START = os.path.join(REPO, "modules", "runner", "start-planner-run")


class EvidencePart(unittest.TestCase):
    def test_entry_is_only_the_kept_path(self):
        with tempfile.TemporaryDirectory() as d:
            os.environ["STATE_DIR"] = d
            feed = os.path.join(d, "planner-feed.md")
            with open(feed, "w") as f:
                f.write("card #1\n")
            mod = SourceFileLoader("spr", START).load_module()
            part = mod.evidence_part("starved: none", "- one\n", feed)
            lines = part.strip().splitlines()
            self.assertEqual(lines[0], "Evidence:")
            self.assertEqual(len(lines), 2)
            path = lines[1][len("1. "):]
            self.assertTrue(lines[1].startswith("1. "))
            self.assertNotIn(" ", path)
            self.assertTrue(path.startswith(claim_gate.kept_dir() + os.sep))
            _, entries = claim_gate.split("body\n" + part)
            self.assertEqual(entries, [path])
            for e in entries:
                self.assertIsNone(claim_gate.entry_problem(e))


if __name__ == "__main__":
    unittest.main()
