"""Test (#3828, part of #1728): a planner item carries problem, found,
approach and unknowns; the post shows them, an item without problem,
found or approach is dropped with one log line, and no post holds the
HOW_TO_READ text or the fixed header.
Run: python3 -I tests/runner/test_planner_item_reasoning.py"""
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SRC = os.path.join(ROOT, "modules", "runner", "start-planner-run")


def load():
    ld = importlib.machinery.SourceFileLoader("spr", SRC)
    spec = importlib.util.spec_from_loader("spr", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def item(**kw):
    it = {"step": "B1", "title": "fix x (part of #1728)",
          "problem": "x hurts", "found": "a.py:3 says: y",
          "approach": "change y because z", "unknowns": "Not checked: q",
          "files": ["a.py"], "accept": "Done when t passes"}
    it.update(kw)
    return it


class Reasoning(unittest.TestCase):
    def test_post_shows_four_lines_in_order(self):
        m = load()
        lines = m.render([item()], 1728).splitlines()
        want = ["1. B1: fix x", "Problem: x hurts",
                "Found: a.py:3 says: y", "Approach: change y because z",
                "Unknowns: Not checked: q", "Files: a.py",
                "Acceptance: Done when t passes"]
        self.assertEqual(lines[2:9], want)

    def test_no_unknowns_no_line(self):
        m = load()
        self.assertNotIn("Unknowns:", m.render([item(unknowns="")], 1))

    def test_no_header_no_how_to_read(self):
        m = load()
        post = m.render([item(), item(step="B2")], 1728)
        self.assertNotIn(m.HOW_TO_READ, post)
        self.assertNotIn("How to read", post)
        self.assertNotIn("no p0-of-", post)
        self.assertTrue(post.startswith("Plan:\n\n1. B1"))

    def test_item_without_required_field_dropped_with_one_log_line(self):
        m = load()
        for k in ("problem", "found", "approach"):
            for bad in ("", "  ", None):
                it = item(step="B9")
                it[k] = bad
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf):
                    kept = m.drop_unreasoned([item(), it])
                self.assertEqual([x["step"] for x in kept], ["B1"])
                out = buf.getvalue().strip().splitlines()
                self.assertEqual(len(out), 1, out)
                self.assertIn("B9", out[0])
                self.assertIn(k, out[0])

    def test_missing_key_dropped_adopt_kept(self):
        m = load()
        it = item()
        del it["found"]
        with contextlib.redirect_stdout(io.StringIO()):
            kept = m.drop_unreasoned([it, {"step": "B2", "adopt": 5}])
        self.assertEqual([x["step"] for x in kept], ["B2"])

    def test_text_is_one_line(self):
        m = load()
        post = m.render([item(problem="a\nFiles: evil")], 1)
        starts = [l for l in post.splitlines() if l.startswith("Files:")]
        self.assertEqual(starts, ["Files: a.py"])

    def test_brief_and_playbook(self):
        d = os.path.join(ROOT, "modules", "runner")
        with open(os.path.join(d, "planner-brief.md")) as f:
            brief = f.read()
        for w in ("problem", "found", "approach", "unknowns",
                  "card history", "lessons", "decisions", "code"):
            self.assertIn(w, brief)
        with open(os.path.join(d, "planner-playbook.md")) as f:
            pb = f.read().lower()
        for w in ("goal", "cause", "options", "smallest step"):
            self.assertIn(w, pb)


if __name__ == "__main__":
    unittest.main()
