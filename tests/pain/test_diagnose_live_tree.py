#!/usr/bin/env python3
"""Pain diagnosis reports a live tree left off main or dirty (#3676, part of #1728).
usage: python3 -I tests/pain/test_diagnose_live_tree.py
A fake PAIN_CLAUDE_CMD changes a temp git repo given as live_tree.
"""
import os, subprocess, sys, unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_cap  # noqa: E402  (hub stub setUp, case() and fake())
from test_cap import diagnose  # noqa: E402

# test_cap.Cap's helpers without its tests, so they do not run twice.
Base = type("Base", (unittest.TestCase,),
            {k: v for k, v in vars(test_cap.Cap).items() if not k.startswith("test_")})


class LiveTree(Base):
    def setUp(self):
        super().setUp()
        self.repo = os.path.join(self.tmp, "live")
        self.git("init", "-q", "-b", "main", self.repo, cwd=self.tmp)
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid",
                 "commit", "-q", "--allow-empty", "-m", "x")
        self.sd = os.path.join(self.tmp, "sensors")
        os.mkdir(self.sd)
        p = os.path.join(self.sd, "chk")
        with open(p, "w") as f:
            f.write("#!/bin/sh\nexit 0\n")  # sensor says cleared
        os.chmod(p, 0o755)
        self.cat = {"kinds": {"state_mismatch": {"sensor": "chk"}}}

    def git(self, *a, cwd=None):
        return subprocess.run(["git"] + list(a), cwd=cwd or self.repo, check=True,
                              capture_output=True, text=True).stdout.strip()

    def run_fake(self, body, cat=None):
        os.environ["PAIN_CLAUDE_CMD"] = self.fake("cd %s && %s" % (self.repo, body))[0]
        try:
            return diagnose.process(self.call, self.case(), cat or self.cat, self.sd, None,
                                    self.said.append, "UTC", 0.05, live_tree=self.repo)
        finally:
            del os.environ["PAIN_CLAUDE_CMD"]

    def test_1_branch_switch_is_named_and_left(self):
        r = self.run_fake("git checkout -q -b fix-by-claude")
        self.assertEqual(r, "escalated-sent")  # not closed, though the sensor cleared
        self.assertIn("branch fix-by-claude", self.said[0])
        self.assertEqual(self.git("rev-parse", "--abbrev-ref", "HEAD"), "fix-by-claude")

    def test_2_dirty_main_is_named(self):
        r = self.run_fake("echo x > stray.txt")
        self.assertEqual(r, "escalated-sent")
        self.assertIn("left dirty", self.said[0])
        self.assertTrue(os.path.exists(os.path.join(self.repo, "stray.txt")))

    def test_3_clean_main_no_report(self):
        self.assertEqual(self.run_fake("true"), "closed")
        self.assertEqual(self.run_fake("true", {"kinds": {}}), "escalated-sent")
        self.assertNotIn("live tree", self.said[0])

    def test_4_brief_says_worktree_only(self):
        b = diagnose.brief({"id": "c"})
        self.assertIn("git worktree add", b)
        self.assertIn("never checkout, branch, commit or pull in the live tree", b)


if __name__ == "__main__":
    unittest.main()
