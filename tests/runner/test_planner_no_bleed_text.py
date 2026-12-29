"""Test (#3817, part of #1728): bleed only orders the items; the
rendered plan has no bleed tag text and the bleed item is first.
Run: python3 -I tests/runner/test_planner_no_bleed_text.py"""
import importlib.machinery
import importlib.util
import os
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "modules", "runner",
                   "start-planner-run")


def load():
    ld = importlib.machinery.SourceFileLoader("spr", SRC)
    spec = importlib.util.spec_from_loader("spr", ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def item(step, title, bleed):
    return {"step": step, "title": title, "files": ["a/" + step],
            "problem": "p", "found": "f", "approach": "a", "accept": "Done when " + step, "bleed": bleed}


class NoBleedText(unittest.TestCase):
    def test_render(self):
        m = load()
        items = [item("B1", "long fix", False),
                 item("B2", "red main", True)]
        picked = m.pick(items, [], "")
        post = m.render(picked, 1728, how=False)
        self.assertNotRegex(post, re.compile(r"stop[ -]the[ -]bleeding",
                                             re.I))
        self.assertLess(post.index("B2"), post.index("B1"))


if __name__ == "__main__":
    unittest.main()
