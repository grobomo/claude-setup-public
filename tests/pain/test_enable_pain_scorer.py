#!/usr/bin/env python3
"""Test modules/pain/enable-pain-scorer.sh with a fake systemctl (#3635).
usage: python3 -I tests/pain/test_enable_pain_scorer.py"""
import os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "..", "modules", "pain", "enable-pain-scorer.sh")


class T(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.bin = os.path.join(t, "bin")
        os.mkdir(self.bin)
        self.log = os.path.join(t, "log")
        fake = os.path.join(self.bin, "systemctl")
        with open(fake, "w") as f:
            f.write('#!/bin/sh\necho "$*" >> "%s"\n' % self.log)
        os.chmod(fake, 0o755)
        self.root = os.path.join(t, "root")
        self.d = os.path.join(self.root, "etc", "systemd", "system")
        os.makedirs(self.d)

    def tearDown(self):
        self.tmp.cleanup()

    def unit(self, name):
        open(os.path.join(self.d, name), "w").write("[Unit]\n")

    def run_it(self, root=True):
        env = {"PATH": self.bin + ":/usr/bin:/bin"}
        if root:
            env["PAIN_SCORER_ROOT"] = self.root
        return subprocess.run(["sh", SCRIPT], env=env, capture_output=True, text=True)

    def calls(self):
        return open(self.log).read().splitlines() if os.path.exists(self.log) else []

    def test_ok(self):
        self.unit("pain-scorer.timer"); self.unit("pain-scorer.service")
        r = self.run_it()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.calls(), ["daemon-reload", "enable --now pain-scorer.timer"])
        self.assertTrue(r.stdout.splitlines()[-1].startswith("pain-scorer.timer enabled"))

    def test_missing_timer(self):
        self.unit("pain-scorer.service")
        r = self.run_it()
        self.assertEqual(r.returncode, 2)
        self.assertFalse(any("enable" in c for c in self.calls()))

    def test_symlink_timer(self):
        self.unit("pain-scorer.service"); self.unit("real")
        os.symlink(os.path.join(self.d, "real"), os.path.join(self.d, "pain-scorer.timer"))
        r = self.run_it()
        self.assertEqual(r.returncode, 2)
        self.assertFalse(any("enable" in c for c in self.calls()))

    @unittest.skipIf(os.getuid() == 0, "needs a non-root user")
    def test_non_root(self):
        r = self.run_it(root=False)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1)
        self.assertIn("root", r.stderr)
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()
