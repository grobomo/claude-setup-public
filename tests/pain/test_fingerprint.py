#!/usr/bin/env python3
"""Pain fingerprint checks (#1775). usage: python3 -I tests/pain/test_fingerprint.py"""
import os, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
from fingerprint import fingerprint, normalize  # noqa: E402


class Fingerprint(unittest.TestCase):
    def test_digits_merge(self):
        self.assertEqual(fingerprint("merger", "stuck_pr", "PR 1057"),
                         fingerprint("merger", "stuck_pr", "PR 1058"))

    def test_hashes_merge(self):
        self.assertEqual(fingerprint("merger", "verdict_stale", "PR 1057 head 3f2a9c1"),
                         fingerprint("merger", "verdict_stale", "PR 1057 head be04dfa"))
        self.assertEqual(normalize("head 3f2a9c1e5d0b7a6f4c3e2d1b0a9f8e7d6c5b4a39"), "head #")

    def test_words_kept(self):
        # a plain word made of hex letters is not a hash
        self.assertEqual(normalize("unit deadbeef-cafe"), "unit deadbeef-cafe")
        self.assertNotEqual(fingerprint("s", "k", "unit a"), fingerprint("s", "k", "unit b"))

    def test_source_and_kind_split(self):
        self.assertNotEqual(fingerprint("a", "k", "x"), fingerprint("b", "k", "x"))
        self.assertNotEqual(fingerprint("a", "k", "x"), fingerprint("a", "j", "x"))

    def test_no_subject(self):
        self.assertEqual(fingerprint("a", "k", None), fingerprint("a", "k", ""))
        self.assertEqual(len(fingerprint("a", "k", None)), 64)


if __name__ == "__main__":
    unittest.main(verbosity=1)
