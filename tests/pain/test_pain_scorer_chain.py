#!/usr/bin/env python3
"""Pain scorer chain and counts (#3092). usage: python3 -I tests/pain/test_pain_scorer_chain.py"""
import os, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
import count_github as G  # noqa: E402


class T(unittest.TestCase):
    def mk(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        p = os.path.join(d, "chain.log")
        for i in range(3):
            C.append(p, {"i": i})
        return p

    def test_verify_ok(self):
        self.assertEqual(C.verify(self.mk()), (True, None))

    def test_missing_file_ok(self):
        self.assertEqual(C.verify("/nonexistent/x"), (True, None))

    def test_edit_line1_fails(self):
        p = self.mk()
        t = open(p).read().replace('"i":0', '"i":9')
        open(p, "w").write(t)
        self.assertEqual(C.verify(p), (False, 2))

    def test_edit_last_line_fails_on_garbage(self):
        p = self.mk()
        open(p, "a").write("not json\n")
        self.assertEqual(C.verify(p), (False, 4))

    def test_counts(self):
        r = G.count_file(os.path.join(HERE, "fixtures", "scorer", "merged-prs.json"))
        self.assertEqual(r, {"merged": 3, "reverted": 1})


if __name__ == "__main__":
    unittest.main()
