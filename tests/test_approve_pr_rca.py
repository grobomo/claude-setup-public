"""#4337: tools/approve-pr refuses a PR that fails the rca row of
tools/grade-worker-pr (exit 8, nothing written); --over-rca overrides.
Offline: a fake gh and a fake secretary."""
import os
import subprocess
import sys
import tempfile
import unittest

D = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
AP = os.path.join(D, "tools", "approve-pr")
H = "0123456789abcdef0123456789abcdef01234567"
GH = """#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
if a[0] == "api":
    print('[[{"filename":"README.md"}]]')
elif a[:2] == ["pr", "view"]:
    print(json.dumps({"state": "OPEN", "headRefOid": os.environ["FH"],
                      "title": os.environ["FTITLE"], "body": os.environ["FBODY"]}))
else:
    sys.exit(1)
"""


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        b = os.path.join(self.t.name, "bin")
        os.mkdir(b)
        sec = '#!/bin/sh\necho "$*" >> %s/sec.log\n' % self.t.name
        for name, src in (("gh", GH), ("sec", sec)):
            p = os.path.join(b, name)
            open(p, "w").write(src)
            os.chmod(p, 0o755)
        self.rv = os.path.join(self.t.name, "rv")

    def run_ap(self, title, body, *extra):
        env = dict(os.environ, PATH=os.path.join(self.t.name, "bin") + ":" + os.environ["PATH"],
                   SECRETARY=os.path.join(self.t.name, "bin", "sec"),
                   REVIEW_DIR=self.rv, PR_REPO="x/pub", FH=H, FTITLE=title,
                   FBODY=body, BOARD_CONFIG="/nonexistent")
        r = subprocess.run([sys.executable, "-I", AP, "7", *extra], env=env,
                           capture_output=True, text=True)
        ok = os.path.exists(os.path.join(self.rv, "pr-7-%s.ok" % H[:12]))
        return r.returncode, r.stdout + r.stderr, ok

    def test_fix_title_no_rca_refused(self):
        rc, out, ok = self.run_ap("#7 fix the thing", "body")
        self.assertEqual(rc, 8, out)
        self.assertIn("rca", out)
        self.assertFalse(ok)
        self.assertFalse(os.path.exists(os.path.join(self.t.name, "sec.log")))

    def test_rca_none_with_reason_passes(self):
        rc, out, ok = self.run_ap("#7 fix the thing", "RCA: none typo in a comment")
        self.assertEqual(rc, 0, out)
        self.assertTrue(ok)

    def test_non_fix_title_passes(self):
        rc, out, ok = self.run_ap("#7 add a thing", "body")
        self.assertEqual(rc, 0, out)
        self.assertTrue(ok)

    def test_over_rca_passes_and_trail_says_so(self):
        rc, out, ok = self.run_ap("#7 fix the thing", "body", "--over-rca", "manager read it")
        self.assertEqual(rc, 0, out)
        self.assertTrue(ok)
        self.assertIn("over rca: manager read it",
                      open(os.path.join(self.t.name, "sec.log")).read())

    def test_over_rca_needs_reason(self):
        rc, out, ok = self.run_ap("#7 fix the thing", "body", "--over-rca")
        self.assertEqual(rc, 4, out)
        self.assertFalse(ok)


if __name__ == "__main__":
    unittest.main()
