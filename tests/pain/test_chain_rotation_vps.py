#!/usr/bin/env python3
"""A rotated chain pushes through receive-chain-line (#3227, part of #1728,
plan step CR-C5). usage: python3 -I tests/pain/test_chain_rotation_vps.py"""
import os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SC = os.path.join(ROOT, "modules", "pain", "scorer")
sys.path.insert(0, SC)
import pain_chain as C  # noqa: E402
RECV = os.path.join(SC, "receive-chain-line")
CHK = os.path.join(SC, "check-chain-fresh")
LIMIT = 3
N = 8  # 8 lines at limit 3 -> segments of 3, 3, 2


def ts(age_min):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ",
                         time.gmtime(time.time() - age_min * 60))


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.src = os.path.join(td.name, "src")
        os.mkdir(self.src)
        self.copy = os.path.join(td.name, "vps-chain.log")
        for i in range(1, N + 1):
            C.append_segment(self.src, {"seq": i, "ts": ts(N - i)},
                             limit=LIMIT)

    def src_lines(self):
        out = []
        for n in C.segments(self.src):
            out += C._lines(os.path.join(self.src, C.seg_name(n)))
        return out

    def push(self, lines):
        """Push lines in order; return the exit code of the first refusal
        (with its line number) or (0, None)."""
        for n, line in enumerate(lines, 1):
            r = subprocess.run([RECV, self.copy], input=line + "\n",
                               capture_output=True, text=True)
            if r.returncode:
                return r.returncode, n
        return 0, None

    def fresh(self):
        return subprocess.run([CHK, self.copy], capture_output=True,
                              text=True)

    def test_rotated_chain_pushes_and_is_fresh(self):
        self.assertEqual(C.segments(self.src), [1, 2, 3])
        self.assertEqual(self.push(self.src_lines()), (0, None))
        self.assertEqual(C._lines(self.copy), self.src_lines())
        self.assertEqual(C.verify(self.copy), (True, None))
        r = self.fresh()
        self.assertEqual((r.returncode, r.stdout.strip()),
                         (0, "fresh seq %d age 0 min" % N))
        with open(self.copy + ".heads") as f:
            heads = f.read().splitlines()
        self.assertEqual(len(heads), N)

    def test_edited_sealed_line_is_refused(self):
        lines = self.src_lines()
        lines[1] = lines[1].replace('"seq":2', '"seq":9')  # sealed segment 1
        self.assertNotEqual(lines[1], self.src_lines()[1])
        code, n = self.push(lines)
        # the next line's prev is the hash of the original, so line 3 fails
        self.assertEqual((code, n), (1, 3))
        self.assertEqual(len(C._lines(self.copy)), 2)  # the bad line landed
        self.assertEqual(self.fresh().returncode, 1)  # and the check sees it

    def test_edited_line_at_boundary_is_refused(self):
        lines = self.src_lines()
        lines[2] = lines[2].replace('"seq":3', '"seq":9')  # last of segment 1
        code, n = self.push(lines)
        self.assertEqual((code, n), (1, 4))  # rotation line has old prev

    def test_edited_copy_fails_the_check(self):
        self.assertEqual(self.push(self.src_lines()), (0, None))
        with open(self.copy) as f:
            txt = f.read().replace('"seq":3', '"seq":9', 1)
        with open(self.copy, "w") as f:
            f.write(txt)
        r = self.fresh()
        self.assertEqual(r.returncode, 1)
        self.assertIn("chain broken", r.stdout)


if __name__ == "__main__":
    unittest.main()
