#!/usr/bin/env python3
"""compare-chain-counts (#3168). usage: python3 -I tests/pain/test_compare_chain_counts.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
CMP = os.path.join(ROOT, "modules", "pain", "scorer", "compare-chain-counts")


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.p = os.path.join(self.d, "c.log")
        self.j = os.path.join(self.d, "own.json")

    def run_cmp(self, head, own, rev=(5, 5)):
        C.append(self.p, {"seq": 1, "merged": head, "reverted": rev[0]})
        with open(self.j, "w") as f:
            json.dump({"merged": own, "reverted": rev[1]}, f)
        r = subprocess.run([CMP, self.p, self.j], capture_output=True,
                           text=True)
        return r.returncode, r.stdout

    def test_equal(self):
        c, o = self.run_cmp(100, 100)
        self.assertEqual(c, 0)
        self.assertEqual(o, "match merged 100/100 reverted 5/5\n")

    def test_within_percent(self):
        self.assertEqual(self.run_cmp(100, 104)[0], 0)

    def test_within_floor(self):
        self.assertEqual(self.run_cmp(10, 12)[0], 0)

    def test_outside_percent(self):
        c, o = self.run_cmp(100, 106)
        self.assertEqual(c, 1)
        self.assertEqual(o, "mismatch merged head 100 own 106\n")

    def test_outside_floor(self):
        self.assertEqual(self.run_cmp(10, 13)[0], 1)

    def test_reverted_outside(self):
        c, o = self.run_cmp(10, 10, rev=(5, 9))
        self.assertEqual(c, 1)
        self.assertEqual(o, "mismatch reverted head 5 own 9\n")

    def test_broken_copy(self):
        with open(self.j, "w") as f:
            json.dump({"merged": 1, "reverted": 1}, f)
        for body in (None, "", "garbage\n",
                     '{"prev":"%s","data":{"merged":1}}\n' % C.GENESIS):
            if body is None:
                if os.path.exists(self.p):
                    os.remove(self.p)
            else:
                with open(self.p, "w") as f:
                    f.write(body)
            r = subprocess.run([CMP, self.p, self.j], capture_output=True,
                               text=True)
            self.assertEqual(r.returncode, 1, body)

    def test_bad_json(self):
        C.append(self.p, {"merged": 1, "reverted": 1})
        for body in ("nope", "[1]", '{"merged":1}', '{"merged":1.5,"reverted":1}'):
            with open(self.j, "w") as f:
                f.write(body)
            r = subprocess.run([CMP, self.p, self.j], capture_output=True,
                               text=True)
            self.assertEqual(r.returncode, 2, body)

    def seg_dir(self, second_first_seq):
        d = os.path.join(self.d, "segs")
        os.mkdir(d)
        for q in (1, 2, 3):
            C.append_segment(d, {"seq": q, "merged": 50, "reverted": 5},
                             limit=3)
        C.append_segment(d, {"seq": second_first_seq, "merged": 100,
                             "reverted": 5}, limit=3)
        with open(self.j, "w") as f:
            json.dump({"merged": 100, "reverted": 5}, f)
        return d

    def test_segments_continue(self):
        d = self.seg_dir(4)
        r = subprocess.run([CMP, d, self.j], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn("merged 100/100", r.stdout)

    def test_segment_seq_restarts(self):
        d = self.seg_dir(1)
        r = subprocess.run([CMP, d, self.j], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn("expected 4", r.stdout)

    def test_usage(self):
        self.assertEqual(subprocess.run([CMP], capture_output=True).returncode, 2)


if __name__ == "__main__":
    unittest.main()
