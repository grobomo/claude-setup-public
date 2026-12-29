#!/usr/bin/env python3
"""Tests: the disk alarm names processes holding deleted files (#4074)."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.realpath(__file__))
SCRIPT = os.path.join(os.path.dirname(HERE), "check-disk-usage.py")


def mkproc(root, pid, comm, target):
    d = os.path.join(root, str(pid))
    os.makedirs(os.path.join(d, "fd"))
    with open(os.path.join(d, "comm"), "w") as f:
        f.write(comm + "\n")
    os.symlink(target, os.path.join(d, "fd", "3"))


def run(proc_root, tmp, pct=85):
    df = os.path.join(tmp, "df")
    with open(df, "w") as f:
        f.write("#!/bin/sh\necho Filesystem a b c d e\n"
                f"echo /dev/x 100 50 50 {pct}% /\n")
    for n in ("du", "card"):
        with open(os.path.join(tmp, n), "w") as f:
            f.write("#!/bin/sh\nexit 0\n")
    for n in ("df", "du", "card"):
        os.chmod(os.path.join(tmp, n), 0o755)
    env = dict(os.environ, PROC_ROOT=proc_root, DISK_DF=df,
               DISK_DU=os.path.join(tmp, "du"),
               DISK_CARD_CMD=os.path.join(tmp, "card"),
               DISK_CLEAN_CMD="true", DISK_JOURNAL="true",
               DISK_LOGDIR=tmp, MASTER_LOG_CMD="true")
    r = subprocess.run([sys.executable, "-I", SCRIPT, "--state",
                        os.path.join(tmp, "state.json")],
                       capture_output=True, text=True, env=env)
    return r.returncode, r.stdout


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.proc = os.path.join(self.t, "proc")
        os.mkdir(self.proc)

    def test_names_only_deleted_holder(self):
        big = os.path.join(self.t, "big (deleted)")
        with open(big, "wb") as f:
            f.truncate(3 * 1073741824)
        live = os.path.join(self.t, "live")
        with open(live, "wb") as f:
            f.truncate(2 * 1073741824)
        mkproc(self.proc, 41, "strayjob", big)
        mkproc(self.proc, 42, "okjob", live)
        rc, out = run(self.proc, self.t)
        self.assertEqual(rc, 0)
        self.assertIn("held deleted: 3.0G pid 41 strayjob", out)
        self.assertNotIn("okjob", out)
        self.assertNotIn("pid 42", out)
        self.assertIn("manager step", out)

    def test_unreadable_pid_skipped(self):
        mkproc(self.proc, 50, "locked", "/nonexistent (deleted)")
        os.chmod(os.path.join(self.proc, "50", "fd"), 0)
        try:
            rc, out = run(self.proc, self.t)
        finally:
            os.chmod(os.path.join(self.proc, "50", "fd"), 0o755)
        self.assertEqual(rc, 0)
        self.assertNotIn("held deleted", out)

    def test_no_holders_text_unchanged(self):
        rc, out = run(self.proc, self.t)
        self.assertEqual(rc, 0)
        self.assertNotIn("held deleted", out)
        self.assertTrue(out.startswith("disk / 85% level 0->"), out)


if __name__ == "__main__":
    unittest.main()
