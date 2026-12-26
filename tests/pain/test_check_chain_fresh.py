#!/usr/bin/env python3
"""check-chain-fresh (#3164). usage: python3 -I tests/pain/test_check_chain_fresh.py"""
import os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain", "scorer"))
import pain_chain as C  # noqa: E402
CHK = os.path.join(ROOT, "modules", "pain", "scorer", "check-chain-fresh")


def ts(age_min):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ",
                         time.gmtime(time.time() - age_min * 60))


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.p = os.path.join(td.name, "c.log")

    def build(self, rows):
        for r in rows:
            C.append(self.p, r)

    def run_chk(self, env=None, path=None):
        e = dict(os.environ)
        e.pop("CHAIN_MAX_AGE_MIN", None)
        e.update(env or {})
        before = open(self.p, "rb").read() if os.path.exists(self.p) else None
        r = subprocess.run([CHK, path or self.p], capture_output=True,
                           text=True, env=e)
        if before is not None:
            self.assertEqual(before, open(self.p, "rb").read())
        return r.returncode, r.stdout

    def test_fresh(self):
        self.build([{"seq": 1, "ts": ts(70)}, {"seq": 2, "ts": ts(10)}])
        c, o = self.run_chk()
        self.assertEqual(c, 0)
        self.assertTrue(o.startswith("fresh seq 2 age"), o)

    def test_stale_and_env(self):
        self.build([{"seq": 1, "ts": ts(180)}])
        self.assertEqual(self.run_chk()[0], 1)
        self.assertEqual(self.run_chk({"CHAIN_MAX_AGE_MIN": "300"})[0], 0)
        for bad in ("abc", "nan", "inf", "0", "-5"):
            self.assertEqual(self.run_chk({"CHAIN_MAX_AGE_MIN": bad})[0], 1)

    def test_seq_repeat(self):
        self.build([{"seq": 1, "ts": ts(20)}, {"seq": 1, "ts": ts(10)}])
        c, o = self.run_chk()
        self.assertEqual(c, 1)
        self.assertIn("line 2", o)

    def test_seq_skip(self):
        self.build([{"seq": 1, "ts": ts(20)}, {"seq": 3, "ts": ts(10)}])
        c, o = self.run_chk()
        self.assertEqual(c, 1)
        self.assertIn("line 2", o)

    def test_seq_not_from_one(self):
        self.build([{"seq": 2, "ts": ts(10)}])
        self.assertEqual(self.run_chk()[0], 1)

    def test_ts_backwards(self):
        self.build([{"seq": 1, "ts": ts(5)}, {"seq": 2, "ts": ts(30)}])
        c, o = self.run_chk()
        self.assertEqual(c, 1)
        self.assertIn("line 2", o)

    def test_bad_ts(self):
        for t in (None, "yesterday", 5, "2026-01-01 00:00:00"):
            os.path.exists(self.p) and os.remove(self.p)
            self.build([{"seq": 1, "ts": ts(20)}, {"seq": 2, "ts": t}])
            c, o = self.run_chk()
            self.assertEqual(c, 1, t)
            self.assertIn("line 2", o)

    def test_edited_line(self):
        self.build([{"seq": 1, "ts": ts(20)}, {"seq": 2, "ts": ts(10)}])
        txt = open(self.p).read().replace('"seq":1', '"seq":9', 1)
        open(self.p, "w").write(txt)
        c, o = self.run_chk()
        self.assertEqual(c, 1)
        self.assertIn("line 2", o)

    def test_missing_empty(self):
        self.assertEqual(self.run_chk(path=self.p)[0], 1)
        open(self.p, "w").close()
        self.assertEqual(self.run_chk()[0], 1)

    def seg_dir(self, second_first_seq):
        """Two segments: seq 1..3, then one starting at second_first_seq."""
        d = os.path.join(os.path.dirname(self.p), "segs")
        os.mkdir(d)
        for i, q in enumerate((1, 2, 3)):
            C.append_segment(d, {"seq": q, "ts": ts(60 - i)}, limit=3)
        C.append_segment(d, {"seq": second_first_seq, "ts": ts(5)}, limit=3)
        C.append(os.path.join(d, C.seg_name(2)),
                 {"seq": second_first_seq + 1, "ts": ts(2)})
        return d

    def test_segments_continue(self):
        d = self.seg_dir(4)
        c, o = self.run_chk(path=d)
        self.assertEqual(c, 0, o)
        self.assertTrue(o.startswith("fresh seq 5 age"), o)

    def test_segment_seq_restarts(self):
        d = self.seg_dir(1)
        c, o = self.run_chk(path=d)
        self.assertEqual(c, 1)
        self.assertIn("line 1", o)

    def test_segment_dir_broken_and_empty(self):
        d = self.seg_dir(4)
        p2 = os.path.join(d, C.seg_name(1))
        txt = open(p2).read().replace('"seq":2', '"seq":7', 1)
        open(p2, "w").write(txt)
        self.assertEqual(self.run_chk(path=d)[0], 1)
        e = os.path.join(os.path.dirname(self.p), "none")
        os.mkdir(e)
        self.assertEqual(self.run_chk(path=e)[0], 1)

    def test_usage(self):
        self.assertEqual(subprocess.run([CHK], capture_output=True)
                         .returncode, 2)


if __name__ == "__main__":
    unittest.main()
