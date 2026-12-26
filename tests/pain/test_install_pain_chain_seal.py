#!/usr/bin/env python3
"""install-pain-chain-seal.sh (#3240), fake chattr in PATH.
usage: python3 -I tests/pain/test_install_pain_chain_seal.py"""
import os, shutil, subprocess, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("SEAL_SH") or os.path.join(HERE, "..", "..", "modules", "pain", "install-pain-chain-seal.sh")


class Seal(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.d = os.path.join(self.t, "d")
        os.mkdir(self.d)
        self.bin = os.path.join(self.t, "bin")
        os.mkdir(self.bin)
        self.log = os.path.join(self.t, "calls")
        p = os.path.join(self.bin, "chattr")
        open(p, "w").write('#!/bin/sh\necho "$1 $2" >> "%s"\n' % self.log)
        os.chmod(p, 0o755)

    def seg(self, *n):
        for i in n:
            open(os.path.join(self.d, "chain-%04d.log" % i), "w").write("x\n")

    def run_t(self, *args):
        env = {"PATH": self.bin + ":/usr/bin:/bin"}
        return subprocess.run(["sh", TOOL, *args], capture_output=True, text=True, env=env)

    def calls(self):
        return open(self.log).read().splitlines() if os.path.exists(self.log) else []

    def test_plan(self):
        self.seg(1, 2, 3)
        r = self.run_t("--root", self.d)
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.d
        self.assertEqual(self.calls(), ["+a " + d, "+i %s/chain-0001.log" % d,
                                        "+i %s/chain-0002.log" % d, "+a %s/chain-0003.log" % d])

    def test_single_segment_gets_no_i(self):
        self.seg(1)
        self.run_t("--root", self.d)
        self.assertEqual(self.calls(), ["+a " + self.d, "+a %s/chain-0001.log" % self.d])

    def test_empty_dir(self):
        self.run_t("--root", self.d)
        self.assertEqual(self.calls(), ["+a " + self.d])

    def test_refuses_without_root(self):
        if os.getuid() == 0:
            self.skipTest("running as root")
        self.seg(1)
        r = self.run_t(self.d)
        self.assertEqual(r.returncode, 1)
        self.assertIn("Refused", r.stderr)
        self.assertEqual(self.calls(), [])

    def test_dry_run_changes_nothing(self):
        self.seg(1, 2)
        r = self.run_t("--root", "--dry-run", self.d)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.calls(), [])
        self.assertIn("chattr +i %s/chain-0001.log" % self.d, r.stdout)
        self.assertIn("chattr +a %s/chain-0002.log" % self.d, r.stdout)
        self.assertNotIn("chattr +i %s/chain-0002.log" % self.d, r.stdout)

    def test_symlink_segment_refused(self):
        os.symlink("/etc/passwd", os.path.join(self.d, "chain-0001.log"))
        r = self.run_t("--root", self.d)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()
