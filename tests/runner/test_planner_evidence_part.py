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

    def test_header_cites_evidence_1(self):
        """#3369: the header line carries '(evidence 1)'; entry 1 is
        the kept file whose second line is the starved line."""
        import importlib.util
        from importlib.machinery import SourceFileLoader as L
        with tempfile.TemporaryDirectory() as d:
            os.environ["STATE_DIR"] = d
            mod = L("spr2", START).load_module()
            items = [{"step": "S1", "title": "t", "files": ["a"],
                      "accept": "x"}]
            text = mod.render(items, 1728)
            head = text.splitlines()[0]
            self.assertTrue(head.startswith(
                "Plan: no p0-of-1728 card is startable"))
            self.assertIn("(evidence 1)", head)
            starved = "starved: 0 startable, 0 standby"
            post = text + mod.evidence_part(starved, text)
            spec = importlib.util.spec_from_loader(
                "cc", L("cc", os.path.join(REPO, "tools", "check-claims")))
            cc = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(cc)
            entries = cc.evidence_entries(post)
            self.assertEqual(len(entries), 1)
            with open(entries[0]) as f:
                self.assertEqual(f.read().splitlines()[1], starved)

    def test_how_to_read_line(self):
        """#3602: line 2 says what the numbered items are."""
        import re
        with tempfile.TemporaryDirectory() as d:
            os.environ["STATE_DIR"] = d
            mod = SourceFileLoader("spr3", START).load_module()
            items = [{"step": "S%d" % n, "title": "t", "files": ["a"],
                      "accept": "x"} for n in (1, 2)]
            lines = mod.render(items, 1).splitlines()
            self.assertTrue(lines[0].startswith(
                "Plan: no p0-of-1 card is startable (evidence 1)."))
            how = lines[1]
            self.assertTrue(how.startswith("How to read this:"))
            for w in ("draft card", "router files", "one worker",
                      "one PR", "not need to reply"):
                self.assertIn(w, how)
            self.assertIsNone(claim_gate.TRIGGERS.search(how))
            nums = [l for l in lines if re.match(r"\d+\.", l)]
            want = [mod.item_lines(it, i)[0]
                    for i, it in enumerate(items, 1)]
            self.assertEqual(nums, want)


if __name__ == "__main__":
    unittest.main()
