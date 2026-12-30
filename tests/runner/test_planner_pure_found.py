"""Test (#4276, part of #1728; RCA 0055): the planner brief tells the
planner to write Found as only tagged says spans, and such a Found
line passes says_line_ok while one with a label word does not.
Run: python3 -I tests/runner/test_planner_pure_found.py
BRIEF_PATH overrides the brief (used by the mutation check)."""
import importlib.machinery
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
BRIEF = os.environ.get("BRIEF_PATH", os.path.join(
    ROOT, "modules", "runner", "planner-brief.md"))
ME = os.path.relpath(os.path.abspath(__file__), os.path.abspath(ROOT))


def load(name, *parts):
    ld = importlib.machinery.SourceFileLoader(
        name, os.path.join(ROOT, *parts))
    spec = importlib.util.spec_from_loader(name, ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


SPR = load("spr", "modules", "runner", "start-planner-run")
CC = load("cc", "tools", "check-claims")
Q1 = "first fixture line of the pure found test"
Q2 = "second fixture line of the pure found test"


def line_of(q):
    with open(os.path.abspath(__file__)) as f:
        for i, l in enumerate(f, 1):
            if l.startswith("# FIXTURE") and q in l:
                return i
    raise AssertionError(q)


# FIXTURE first fixture line of the pure found test
# FIXTURE second fixture line of the pure found test


def found_line(label):
    f = "%s:%d says: \"%s\". %s:%d says: \"%s\"." % (
        ME, line_of(Q1), "FIXTURE " + Q1, ME, line_of(Q2), "FIXTURE " + Q2)
    if label:
        f = label + " " + f
    item = {"step": "S", "title": "t", "files": ["a"], "problem": "p",
            "found": f, "approach": "a", "accept": "x"}
    text = SPR.render([item], None)
    refs = SPR.quote_refs(text)
    text = SPR.tag_quotes(text, 0, refs)
    ev = [r for r in refs]
    line = [l for l in text.splitlines() if l.startswith("Found: ")][0]
    return line[len("Found: "):], ev


class T(unittest.TestCase):
    def test_rule_present(self):
        text = open(BRIEF).read()
        rule = [l for l in text.splitlines() if "only PATH:LINE says:" in l]
        self.assertEqual(len(rule), 1, "rule line missing")
        self.assertIn("with no label", rule[0])

    def test_pure_found_passes(self):
        line, ev = found_line("")
        self.assertEqual(len(ev), 2, line)
        self.assertTrue(CC.says_line_ok(line, ev, {}), line)

    def test_label_word_fails(self):
        line, ev = found_line("Checked:")
        self.assertFalse(CC.says_line_ok(line, ev, {}), line)


if __name__ == "__main__":
    unittest.main()
