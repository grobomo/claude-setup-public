#!/usr/bin/env python3
"""tools/verify-pain-chain (#3136). usage: python3 -I tests/pain/test_verify_pain_chain.py"""
import os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
TOOL = os.path.join(ROOT, "tools", "verify-pain-chain")


def run(*a):
    return subprocess.run([TOOL, *a], capture_output=True, text=True)


def snap(d):
    return {n: open(os.path.join(d, n), "rb").read() for n in os.listdir(d)}


class T(unittest.TestCase):
    def mk(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        p = os.path.join(td.name, "chain.log")
        for i in range(3):
            C.append(p, {"i": i})
        return p

    def test_intact(self):
        p = self.mk()
        d = os.path.dirname(p)
        before = snap(d)
        mt = os.stat(p).st_mtime_ns
        r = run(p)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(snap(d), before)
        self.assertEqual(os.stat(p).st_mtime_ns, mt)

    def test_edited_names_line(self):
        p = self.mk()
        t = open(p).read().replace('"i":0', '"i":9')
        open(p, "w").write(t)
        d = os.path.dirname(p)
        before = snap(d)
        r = run(p)
        self.assertEqual(r.returncode, 1)
        self.assertIn("line 2", r.stdout)
        self.assertEqual(snap(d), before)

    def test_missing(self):
        r = run("/nonexistent/chain.log")
        self.assertEqual(r.returncode, 2)

    def test_no_args(self):
        self.assertEqual(run().returncode, 2)


if __name__ == "__main__":
    unittest.main()
