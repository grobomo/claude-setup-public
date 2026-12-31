#!/usr/bin/env python3
"""#4481: start-planner-run drops a quote not on its origin/main line.
usage: python3 -I tests/runner/test_planner_quote_check.py"""
import importlib.machinery, importlib.util, os, subprocess, tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
P = os.path.join(ROOT, "modules", "runner", "start-planner-run")
ld = importlib.machinery.SourceFileLoader("spr", P)
spec = importlib.util.spec_from_loader("spr", ld)
spr = importlib.util.module_from_spec(spec)
ld.exec_module(spr)

TRUE_Q = "the quick  brown fox jumps"
FALSE_Q = "a line that is not there"


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        g = ["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@x"]
        subprocess.run(g + ["init", "-q", "-b", "main"], check=True)
        with open(os.path.join(d, "f.txt"), "w") as f:
            f.write("one\nthe quick brown fox jumps over\n")
        subprocess.run(g + ["add", "."], check=True)
        subprocess.run(g + ["commit", "-qm", "x"], check=True)
        subprocess.run(g + ["update-ref", "refs/remotes/origin/main",
                            "HEAD"], check=True)
        self.old = spr.REPO
        spr.REPO = d
        self.addCleanup(setattr, spr, "REPO", self.old)

    def item(self, found):
        return {"step": "s", "title": "t", "problem": "p", "found": found,
                "approach": "a", "files": ["x"], "accept": "y"}

    def test_true_kept_false_dropped(self):
        t = f'f.txt:2 says: "{TRUE_Q}"'
        fl = f'f.txt:1 says: "{FALSE_Q}"'
        out = spr.drop_false_quotes([self.item(f"{t}; {fl}")])
        found = out[0]["found"]
        self.assertIn("f.txt:2 says", found)
        self.assertNotIn(FALSE_Q, found)

    def test_only_fact_false_drops_item(self):
        it = self.item(f'f.txt:2 says: "{FALSE_Q}"')
        out = spr.drop_unreasoned(spr.drop_false_quotes([it]))
        self.assertEqual(out, [])

    def test_missing_file_or_line(self):
        for ref in ("nope.txt:1", "f.txt:99", "../x:1"):
            it = self.item(f'{ref} says: "{TRUE_Q}" ok')
            out = spr.drop_false_quotes([it])
            self.assertNotIn(TRUE_Q, out[0]["found"])


if __name__ == "__main__":
    unittest.main()
