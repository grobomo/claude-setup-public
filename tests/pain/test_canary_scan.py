#!/usr/bin/env python3
"""canary_scan.py (#3179). usage: python3 -I tests/pain/test_canary_scan.py"""
import json, os, shutil, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
TOOL = os.environ.get("CANARY_SCAN_PY") or os.path.join(ROOT, "modules", "pain", "scorer", "canary_scan.py")
TOK = "zq7-CANARY-0123456789"


class Canary(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)

    def run_t(self, prs, tok=TOK + "\n", raw=None, tokfile=True):
        tf, jf = os.path.join(self.t, "t"), os.path.join(self.t, "j")
        if tokfile:
            open(tf, "w").write(tok)
        elif os.path.exists(tf):
            os.remove(tf)
        open(jf, "w").write(raw if raw is not None else json.dumps(prs))
        r = subprocess.run([sys.executable, "-I", TOOL, tf, jf], capture_output=True, text=True)
        self.assertNotIn(TOK, r.stdout + r.stderr)
        return r

    def test_comment(self):
        prs = [{"number": 7, "comments": [{"body": "x"}, {"body": "a " + TOK}]}]
        r = self.run_t(prs)
        self.assertEqual((r.returncode, r.stdout), (1, "canary token in PR 7 comment 2\n"))

    def test_title_body_review(self):
        prs = [{"number": 1, "title": TOK}, {"number": 2, "body": TOK},
               {"number": 3, "reviews": [{"body": TOK}]}]
        r = self.run_t(prs)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout.splitlines(), ["canary token in PR 1 title",
                         "canary token in PR 2 body", "canary token in PR 3 review 1"])

    def test_clean_and_missing_keys(self):
        r = self.run_t([{"number": 1}, {"number": 2, "title": "t"}, {"number": 3, "comments": None}])
        self.assertEqual((r.returncode, r.stdout), (0, "no canary token in 3 PRs\n"))

    def test_token_spaces_stripped(self):
        r = self.run_t([{"number": 4, "body": TOK}], tok=" " + TOK[:5] + " " + TOK[5:] + " \n")
        self.assertEqual(r.returncode, 1)

    def test_bad_input(self):
        self.assertEqual(self.run_t([], tok="a" * 15).returncode, 2)
        self.assertEqual(self.run_t(None, raw="{nope").returncode, 2)
        self.assertEqual(self.run_t(None, raw="{}").returncode, 2)
        self.assertEqual(self.run_t([], tokfile=False).returncode, 2)

    def test_usage(self):
        r = subprocess.run([sys.executable, "-I", TOOL], capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)


if __name__ == "__main__":
    unittest.main()
