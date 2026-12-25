#!/usr/bin/env python3
"""A duplicated peer name is refused by check-group-peers (#2823)."""
import os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_check_group_peers import run


class T(unittest.TestCase):
    def test_dup(self):
        rc, out, err = run("a ssh-a 5\nb ssh-b 5\nb ssh-c 9  # again\n")
        self.assertEqual((rc, out), (1, ""))
        self.assertEqual(len(err.splitlines()), 1)
        self.assertIn("duplicate peer: b", err)

    def test_clean(self):
        rc, out, err = run("a ssh-a 5\nb ssh-b 5\n")
        self.assertEqual((rc, out, err), (0, "peers: 2 (a, b)\n", ""))


if __name__ == "__main__":
    unittest.main()
