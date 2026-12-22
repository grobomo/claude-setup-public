#!/usr/bin/env python3
"""Tests for modules/failover/epoch-authority (#2044)."""
import os
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.environ.get("EPOCH_SCRIPT") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..",
    "modules", "failover", "epoch-authority")


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.f = os.path.join(self.d.name, "epoch")
        self.env = dict(os.environ, EPOCH_FILE=self.f)
        self.env.pop("SSH_ORIGINAL_COMMAND", None)

    def tearDown(self):
        self.d.cleanup()

    def run_(self, *args, env=None, popen=False):
        cmd = [sys.executable, "-I", SCRIPT, *args]
        kw = dict(env=env or self.env, capture_output=True, text=True)
        return subprocess.run(cmd, **kw)

    def write(self, text):
        with open(self.f, "w") as fh:
            fh.write(text)

    def test_init_get_bump(self):
        self.assertEqual(self.run_("init", "5").returncode, 0)
        self.assertEqual(self.run_("get").stdout.strip(), "5")
        r = self.run_("bump", "--from", "5")
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "6"))
        self.assertEqual(self.run_("get").stdout.strip(), "6")

    def test_cas_mismatch_never_decreases(self):
        self.write("7\n")
        for n in ("3", "6", "8"):
            self.assertEqual(self.run_("bump", "--from", n).returncode, 4)
        self.assertEqual(self.run_("get").stdout.strip(), "7")

    def test_lost_or_empty_refused_not_reset(self):
        self.assertEqual(self.run_("get").returncode, 3)
        self.assertEqual(self.run_("bump", "--from", "0").returncode, 3)
        self.assertFalse(os.path.exists(self.f))
        for bad in ("", "\n", "abc\n", "-1\n", "5 6\n"):
            self.write(bad)
            self.assertEqual(self.run_("bump", "--from", "0").returncode, 3)
            with open(self.f) as fh:
                self.assertEqual(fh.read(), bad)

    def test_missing_dir_is_3_no_traceback(self):
        self.env["EPOCH_FILE"] = os.path.join(self.d.name, "nodir", "epoch")
        for args in (("bump", "--from", "0"), ("get",)):
            r = self.run_(*args)
            self.assertEqual(r.returncode, 3)
            self.assertNotIn("Traceback", r.stderr)
            self.assertIn("restore it by hand", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.d.name, "nodir")))

    def test_bad_hold_seconds_is_2(self):
        self.write("4\n")
        for bad in ("x", "", "nan", "inf", "-1"):
            r = self.run_("bump", "--from", "4",
                          env=dict(self.env, EPOCH_HOLD_SECONDS=bad))
            self.assertEqual(r.returncode, 2, bad)
            self.assertNotIn("Traceback", r.stderr)
            self.assertEqual(self.run_("get").stdout.strip(), "4")

    def test_init_never_overwrites(self):
        self.write("9\n")
        self.assertEqual(self.run_("init", "0").returncode, 2)
        self.assertEqual(self.run_("get").stdout.strip(), "9")

    def test_forced_command(self):
        self.write("1\n")
        ok = dict(self.env, SSH_ORIGINAL_COMMAND="bump --from 1")
        r = self.run_(env=ok)
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "2"))
        marker = os.path.join(self.d.name, "pwned")
        for cmd in ("sh -c 'touch %s'" % marker, "get; touch " + marker,
                    "bash", "init 0", "bump --from 2 && id", "",
                    "bump --from $(touch %s)" % marker):
            env = dict(self.env, SSH_ORIGINAL_COMMAND=cmd)
            self.assertEqual(self.run_(env=env).returncode, 2, cmd)
        self.assertFalse(os.path.exists(marker))
        self.assertEqual(self.run_("get").stdout.strip(), "2")

    def test_forced_ignores_argv(self):
        self.write("1\n")
        env = dict(self.env, SSH_ORIGINAL_COMMAND="get")
        self.assertEqual(self.run_("bump", "--from", "1", env=env)
                         .stdout.strip(), "1")

    def test_race_two_processes_one_winner(self):
        self.write("0\n")
        env = dict(self.env, EPOCH_HOLD_SECONDS="0.5")
        cmd = [sys.executable, "-I", SCRIPT, "bump", "--from", "0"]
        ps = [subprocess.Popen(cmd, env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE, text=True)
              for _ in range(2)]
        codes = sorted(p.wait() for p in ps)
        for p in ps:
            p.stdout.close()
            p.stderr.close()
        self.assertEqual(codes, [0, 4])
        self.assertEqual(self.run_("get").stdout.strip(), "1")


if __name__ == "__main__":
    unittest.main()
