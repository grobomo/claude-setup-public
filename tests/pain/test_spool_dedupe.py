#!/usr/bin/env python3
"""Pain spool keeps one entry per fingerprint while the hub is down (#2319).
usage: python3 -I tests/pain/test_spool_dedupe.py
"""
import os, shutil, sys, tempfile, unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "pain"))
import spool  # noqa: E402


def body(fp, source="sync.check"):
    return {"kind": "k", "text": "t", "source": source, "fingerprint": fp}


class Dedupe(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.path = os.path.join(self.d, "spool.jsonl")

    def lines(self):
        return open(self.path).read().splitlines()

    def test_ten_appends_one_fingerprint_leave_one(self):
        for i in range(10):
            spool.append("k%d" % i, body("fp-a"), d=self.d, now=1000 + i)
        self.assertEqual(len(self.lines()), 1)

    def test_two_fingerprints_leave_two(self):
        for i in range(6):
            spool.append("k%d" % i, body("fp-%d" % (i % 2)), d=self.d, now=1000)
        self.assertEqual(len(self.lines()), 2)

    def test_expired_entry_does_not_block(self):
        spool.append("old", body("fp-a"), d=self.d, now=1000)
        spool.append("new", body("fp-a"), d=self.d, now=1000 + spool.MAX_AGE + 1)
        self.assertEqual(len(self.lines()), 2)

    def test_no_fingerprint_always_appended(self):
        for i in range(3):
            spool.append("k%d" % i, {"kind": "k", "text": "t"}, d=self.d, now=1000)
        self.assertEqual(len(self.lines()), 3)

    def test_self_pain_file_dedupes_too(self):
        for i in range(3):
            spool.append("k%d" % i, body("fp-s", "pain.responder"), d=self.d, now=1000)
        self.assertEqual(len(open(os.path.join(self.d, "self-pain.jsonl")).read().splitlines()), 1)

    def test_drain_sends_and_empties(self):
        for i in range(4):
            spool.append("k%d" % i, body("fp-%d" % (i % 2)), d=self.d, now=1000)
        sent = []
        res = spool.drain(lambda k, b: sent.append(k) or True, d=self.d, now=1100)
        self.assertEqual(res, (2, 0, 0))
        self.assertEqual(sent, ["k0", "k1"])
        self.assertEqual(self.lines(), [])


if __name__ == "__main__":
    unittest.main()
