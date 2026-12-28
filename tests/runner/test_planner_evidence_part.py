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
            self.assertEqual(len(entries), 2)
            with open(entries[0]) as f:
                self.assertEqual(f.read().splitlines()[1], starved)

    def test_how_to_read_line(self):
        """#3602: line 2 is the How-to-read line; #3672: a pure quote
        of its start with an evidence tag."""
        import re
        with tempfile.TemporaryDirectory() as d:
            os.environ["STATE_DIR"] = d
            mod = SourceFileLoader("spr3", START).load_module()
            items = [{"step": "S%d" % n, "title": "t", "files": ["a"],
                      "accept": "x"} for n in (1, 2)]
            lines = mod.render(items, 1).splitlines()
            self.assertTrue(lines[0].startswith(
                "Plan: no p0-of-1 card is startable (evidence 1)."))
            nums = [l for l in lines if re.match(r"\d+\.", l)]
            want = [mod.item_lines(it, i)[0]
                    for i, it in enumerate(items, 1)]
            self.assertEqual(nums, want)


def how_lineno():
    """Line of the HOW_TO_READ assignment, found now, not by hand."""
    with open(START, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            if line.startswith("HOW_TO_READ = "):
                return n
    raise AssertionError("no HOW_TO_READ line")


FAKE = """import json, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    q = [l for l in s.splitlines() if "How to read this" in l]
    print(json.dumps({"claims": [{"claim": "x", "quote": l,
          "evidence": None} for l in q]}))
    sys.exit(0)
print(json.dumps({"verdict": "no"}))
"""


class HowQuote(unittest.TestCase):
    """#3672 (part of #1728): the How-to-read line is a quote with an
    evidence tag, so the claim gate checks it in code."""

    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        os.environ["STATE_DIR"] = self.d.name
        self.mod = SourceFileLoader("spr4", START).load_module()
        items = [{"step": "S%d" % n, "title": "t", "files": ["a"],
                  "accept": "x"} for n in (1, 2)]
        self.text = self.mod.render(items, 1)
        self.part = self.mod.evidence_part("starved: 0", self.text)

    def tearDown(self):
        self.d.cleanup()

    def test_1_line_quotes_start_with_tag(self):
        import re
        how = self.text.splitlines()[1]
        m = re.fullmatch(r'"([^"]+)" \(evidence 2\)\.', how)
        self.assertIsNotNone(m, how)
        self.assertTrue(self.mod.HOW_TO_READ.startswith(m.group(1)))
        self.assertGreaterEqual(len(m.group(1)), 20)
        lines = self.part.strip().splitlines()
        self.assertEqual(lines[2], "2. modules/runner/start-planner-run:%d"
                         % how_lineno())
        self.assertIsNone(claim_gate.entry_problem(lines[2][3:]))

    def gate(self, post):
        import subprocess
        fake = os.path.join(self.d.name, "fake.py")
        with open(fake, "w") as f:
            f.write(FAKE)
        reply = os.path.join(self.d.name, "reply")
        with open(reply, "w") as f:
            f.write(post)
        env = dict(os.environ, CHECK_CLAIMS_MODEL="python3 -I " + fake,
                   CHECK_CLAIMS_STATE=os.path.join(self.d.name, "st"),
                   CHECK_CLAIMS_TIMEOUT="4", PAIN_CMD="true")
        env.pop("CHECK_CLAIMS_ACTIVE", None)
        return subprocess.run(
            [sys.executable, "-I", os.path.join(REPO, "tools", "check-claims"),
             reply], env=env, capture_output=True, text=True)

    def test_2_line_alone_passes_gate(self):
        how = self.text.splitlines()[1]
        part = self.mod.evidence_part("starved: 0", how)
        r = self.gate(how + "\n" + part)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_2b_fake_refuses_untagged_line(self):
        """Control: the fake really refuses; without the quote form the
        same words are refused."""
        how = self.mod.HOW_TO_READ
        r = self.gate(how + "\n" + self.mod.evidence_part("s", how))
        self.assertNotEqual(r.returncode, 0)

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
