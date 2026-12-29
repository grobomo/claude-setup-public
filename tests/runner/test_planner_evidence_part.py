"""Tests for evidence_part in modules/runner/start-planner-run (#3360,
part of #1728). Run: python3 -I tests/runner/test_planner_evidence_part.py
The Evidence entry must be only the kept path: a trailing note reads as
more entries and the claim gate (#1607) refuses the post."""
import os
import subprocess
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


CC = os.path.join(REPO, "tools", "check-claims")
FAKE = r"""
import json, re, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    out = []
    for l in s.splitlines():
        for m in re.finditer(r'"[^"]{20,}"', l):
            if " says: " in l:
                out.append({"claim": "c", "quote": m.group(0), "evidence": ""})
    print(json.dumps({"claims": out}))
else:
    print(json.dumps({"verdict": "no"}))
"""


class QuoteEntries(unittest.TestCase):
    """#4122 (part of #1728): 'PATH:LINE says: "QUOTE"' gets its own
    Evidence entry and a tag, so the gate needs no model pick."""

    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        os.environ["STATE_DIR"] = self.d.name
        self.mod = SourceFileLoader("spr5", START).load_module()
        rel = "tools/README.md"
        with open(os.path.join(REPO, rel), encoding="utf-8") as f:
            for n, l in enumerate(f, 1):
                if len(l.strip()) >= 30 and '"' not in l:
                    self.ref, self.q = f"{rel}:{n}", " ".join(l.split())
                    break
        with open(os.path.join(self.d.name, "fake.py"), "w") as f:
            f.write(FAKE)

    def tearDown(self):
        self.d.cleanup()

    def post(self, ref, quote):
        it = {"step": "S1", "title": "t", "files": ["a"], "problem": "p",
              "found": f'{ref} says: "{quote}"', "approach": "a",
              "accept": "x"}
        text = self.mod.render([it], 1)
        return self.mod.with_evidence("starved: 0", text)

    def run_gate(self, post):
        pf = os.path.join(self.d.name, "post.md")
        with open(pf, "w") as f:
            f.write(post)
        env = dict(os.environ, PAIN_CMD="true",
                   CHECK_CLAIMS_STATE=os.path.join(self.d.name, "st"),
                   CHECK_CLAIMS_TIMEOUT="10",
                   CHECK_CLAIMS_MODEL="python3 -I " + os.path.join(
                       self.d.name, "fake.py"))
        return subprocess.run(["python3", "-I", CC, pf], env=env,
                              capture_output=True, text=True)

    def test_1_found_quote_gets_entry_and_passes(self):
        post = self.post(self.ref, self.q)
        self.assertIn(f'"{self.q}" (evidence 2)', post)
        self.assertTrue(post.rstrip().endswith("2. " + self.ref))
        r = self.run_gate(post)
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)

    def test_2_quote_not_on_line_adds_nothing(self):
        other = self.ref.rsplit(":", 1)[0] + ":1"
        post = self.post(other, self.q)
        self.assertNotIn("(evidence 2)", post)
        self.assertEqual(post.split("Evidence:")[1].count("\n"), 2)

    def test_3_short_quote_adds_nothing(self):
        self.assertEqual(self.mod.quote_refs(
            f'{self.ref} says: "{self.q[:10]}"'), [])

    def test_4_two_quotes_same_line_one_entry(self):
        t = (f'{self.ref} says: "{self.q}" and {self.ref} says: '
             f'"{self.q}"')
        self.assertEqual(self.mod.quote_refs(t), [self.ref])
        self.assertEqual(self.mod.tag_quotes(t, 1, [self.ref]).count(
            "(evidence 2)"), 2)

    def test_5_retag_is_idempotent(self):
        t = f'{self.ref} says: "{self.q}"'
        once = self.mod.tag_quotes(t, 1, [self.ref])
        self.assertEqual(self.mod.tag_quotes(once, 1, [self.ref]), once)

    def test_6_tagged_body_keeps_entry_2(self):
        """#4123: the revise path passes a body already tagged."""
        first = self.post(self.ref, self.q)
        body = first.split("\nEvidence:")[0] + "\n"
        self.assertIn("(evidence 2)", body)
        again = self.mod.with_evidence("starved: 0", body)
        self.assertIn(f'"{self.q}" (evidence 2)', again)
        self.assertNotIn("(evidence 3)", again)
        self.assertTrue(again.rstrip().endswith("2. " + self.ref))
        r = self.run_gate(again)
        self.assertEqual(r.returncode, 0, r.stderr + r.stdout)


if __name__ == "__main__":
    unittest.main()
