#!/usr/bin/env python3
"""split-chain-copy (#3214). usage: python3 -I tests/pain/test_split_chain_copy.py"""
import os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
TOOL = os.path.join(ROOT, "modules", "pain", "scorer", "split-chain-copy")
VERIFY = os.path.join(ROOT, "tools", "verify-pain-chain")


def run(tool, *a):
    return subprocess.run([tool, *a], capture_output=True, text=True)


def read(d):
    return {n: open(os.path.join(d, n), "rb").read()
            for n in sorted(os.listdir(d))}


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.t = td.name

    def rotated(self):
        src = os.path.join(self.t, "src")
        os.mkdir(src)
        for i in range(7):
            C.append_segment(src, {"i": i}, limit=3)
        joined = os.path.join(self.t, "vps.log")
        with open(joined, "wb") as out:
            for n in C.segments(src):
                out.write(open(os.path.join(src, C.seg_name(n)), "rb").read())
        return src, joined

    def test_roundtrip(self):
        src, joined = self.rotated()
        self.assertEqual(len(C.segments(src)), 3)
        dst = os.path.join(self.t, "dst")
        r = run(TOOL, joined, dst)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(read(dst), read(src))
        v = run(VERIFY, dst)
        self.assertEqual((v.returncode, v.stdout.strip()), (0, "chain ok"))

    def test_empty_existing_dir_ok(self):
        _, joined = self.rotated()
        dst = os.path.join(self.t, "e")
        os.mkdir(dst)
        self.assertEqual(run(TOOL, joined, dst).returncode, 0)

    def test_refuses_nonempty_dir(self):
        _, joined = self.rotated()
        dst = os.path.join(self.t, "dst")
        os.mkdir(dst)
        open(os.path.join(dst, "x"), "w").write("keep")
        self.assertEqual(run(TOOL, joined, dst).returncode, 1)
        self.assertEqual(os.listdir(dst), ["x"])

    def test_unrotated_is_one_segment(self):
        p = os.path.join(self.t, "one.log")
        for i in range(3):
            C.append(p, {"i": i})
        dst = os.path.join(self.t, "dst")
        self.assertEqual(run(TOOL, p, dst).returncode, 0)
        self.assertEqual(os.listdir(dst), ["chain-0001.log"])

    def test_bad_segment_number(self):
        p = os.path.join(self.t, "bad.log")
        C.append(p, {"i": 0})
        C.append(p, {"i": 1, "segment": 5})
        dst = os.path.join(self.t, "dst")
        self.assertEqual(run(TOOL, p, dst).returncode, 1)
        self.assertFalse(os.path.exists(dst))

    def test_usage(self):
        self.assertEqual(run(TOOL).returncode, 2)
        self.assertEqual(run(TOOL, "a", "b", "c").returncode, 2)
        self.assertEqual(run(TOOL, "/nonexistent", self.t + "/d").returncode, 2)


if __name__ == "__main__":
    unittest.main()
