#!/usr/bin/env python3
"""Tests for modules/deadman/check-group-peers (#2803)."""
import os, subprocess, sys, tempfile, unittest

CHECK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "deadman", "check-group-peers")


def run(content, self_name="a"):
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "peers")
        if content is not None:
            with open(p, "w") as f:
                f.write(content)
        env = dict(os.environ, GROUP_PEERS=p, GROUP_SELF=self_name)
        r = subprocess.run([sys.executable, "-I", CHECK], env=env, capture_output=True, text=True)
        return r.returncode, r.stdout, r.stderr


class T(unittest.TestCase):
    def test_good(self):
        rc, out, err = run("a ssh-a 5\nb ssh-b 5  # note\n# c\n\n")
        self.assertEqual((rc, out, err), (0, "peers: 2 (a, b)\n", ""))

    def test_missing(self):
        rc, out, err = run(None)
        self.assertEqual((rc, out), (1, ""))
        self.assertEqual(len(err.splitlines()), 1)
        self.assertIn("no peers file", err)

    def test_empty(self):
        for content in ("", "\n# only a comment\n  \n"):
            rc, out, err = run(content)
            self.assertEqual((rc, out), (1, ""))
            self.assertEqual(len(err.splitlines()), 1)
            self.assertIn("empty", err)

    def test_bad_line(self):
        for bad in ("b ssh-b\n", "b ssh-b x\n"):  # short, bad grace (a repeat: _dup test)
            rc, out, err = run("a ssh-a 5\n" + bad)
            self.assertEqual((rc, out), (1, ""), bad)
            self.assertIn("bad or repeated", err)
            self.assertEqual(len(err.strip().splitlines()), 1 + ("x" in bad), bad)  # bad grace adds deadman-check's own line

    def test_self_absent(self):
        rc, out, err = run("a ssh-a 5\nb ssh-b 5\n", self_name="z")
        self.assertEqual((rc, out), (1, ""))
        self.assertIn("GROUP_SELF", err)
        rc, _, err = run("a ssh-a 5\n", self_name="")
        self.assertEqual(rc, 1)


if __name__ == "__main__":
    unittest.main()
