#!/usr/bin/env python3
"""receive-chain-line (#3149). usage: python3 -I tests/pain/test_receive_chain_line.py"""
import os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
RECV = os.path.join(ROOT, "modules", "pain", "scorer", "receive-chain-line")
VERIFY = os.path.join(ROOT, "tools", "verify-pain-chain")


def recv(p, text):
    return subprocess.run([RECV, p], input=text.encode(),
                          capture_output=True).returncode


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.src = os.path.join(td.name, "src.log")
        self.copy = os.path.join(td.name, "copy.log")
        for i in range(3):
            C.append(self.src, {"i": i})
        self.lines = open(self.src).read().splitlines()
        with open(self.copy, "w") as f:
            f.write("\n".join(self.lines[:2]) + "\n")

    def body(self):
        return open(self.copy, "rb").read()

    def refused(self, text):
        before = self.body()
        self.assertEqual(recv(self.copy, text), 1)
        self.assertEqual(self.body(), before)

    def test_good_line_appended(self):
        self.assertEqual(recv(self.copy, self.lines[2] + "\n"), 0)
        self.assertEqual(self.body().decode(), "\n".join(self.lines) + "\n")
        self.assertEqual(subprocess.run([VERIFY, self.copy]).returncode, 0)

    def test_empty_copy_takes_genesis(self):
        os.remove(self.copy)
        self.assertEqual(recv(self.copy, self.lines[0]), 0)
        self.assertEqual(subprocess.run([VERIFY, self.copy]).returncode, 0)

    def test_wrong_prev(self):
        self.refused(self.lines[0] + "\n")

    def test_repeat(self):
        self.assertEqual(recv(self.copy, self.lines[2]), 0)
        self.refused(self.lines[2] + "\n")

    def test_not_json(self):
        self.refused("hello\n")
        self.refused("[1]\n")
        self.refused("")

    def test_two_lines(self):
        self.refused(self.lines[2] + "\n" + self.lines[2] + "\n")

    def test_broken_copy(self):
        with open(self.copy, "w") as f:
            f.write("junk\n")
        self.refused(self.lines[2])

    def test_usage(self):
        self.assertEqual(subprocess.run([RECV]).returncode, 2)


if __name__ == "__main__":
    unittest.main()
