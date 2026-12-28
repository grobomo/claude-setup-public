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

    def test_post_has_no_header_and_one_entry(self):
        """#3828 (was #3369, #3602): no fixed header and no How-to-read
        line; the evidence part is the one kept file."""
        import importlib.util
        from importlib.machinery import SourceFileLoader as L
        with tempfile.TemporaryDirectory() as d:
            os.environ["STATE_DIR"] = d
            mod = L("spr2", START).load_module()
            items = [{"step": "S%d" % n, "title": "t", "files": ["a"],
                      "problem": "p", "found": "f", "approach": "a",
                      "accept": "x"} for n in (1, 2)]
            text = mod.render(items, 1728)
            self.assertTrue(text.startswith("Plan:\n\n1. S1: t\n"))
            self.assertNotIn("(evidence", text)
            self.assertNotIn("no p0-of-", text)
            self.assertNotIn("How to read", text)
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


class HowQuote(unittest.TestCase):
    """#3672 (part of #1728): the How-to-read line is a quote with an
    evidence tag, so the claim gate checks it in code."""

    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        os.environ["STATE_DIR"] = self.d.name
        self.mod = SourceFileLoader("spr4", START).load_module()
        items = [{"step": "S%d" % n, "title": "t", "files": ["a"],
                  "problem": "p", "found": "f", "approach": "a", "accept": "x"} for n in (1, 2)]
        self.text = self.mod.render(items, 1)
        self.part = self.mod.evidence_part("starved: 0", self.text)

    def tearDown(self):
        self.d.cleanup()

    def test_3_case_and_added_word_match(self):
        q = self.mod.quotes_how
        self.assertTrue(q('line 2: "YOU DO NOT NEED TO REPLY" no evidence'))
        self.assertTrue(q("each numbered item is really a draft card"))
        self.assertTrue(q("you do not really need to reply here"))

    def test_4_no_clause_no_match(self):
        q = self.mod.quotes_how
        self.assertFalse(q('"Plan: no p0-of-1 card is startable" unproven'))
        self.assertFalse(q("you do need a reply"))


if __name__ == "__main__":
    unittest.main()
