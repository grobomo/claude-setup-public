#!/usr/bin/env python3
"""Fingerprint merge tests (#1775). usage: python3 -I tests/pain/test_fingerprint.py"""
import os, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "pain"))
import fingerprint as fp  # noqa: E402


def f(subject, source="sensor.merge", kind="past_due"):
    return fp.compute(source, kind, subject)


class Merge(unittest.TestCase):
    def test_digits_merge(self):
        self.assertEqual(f("PR 1057"), f("PR 1058"))

    def test_hashes_merge(self):
        self.assertEqual(f("PR 1057 head a1b2c3d4e5f6"), f("PR 1057 head 9f8e7d6c5b4a"))
        self.assertEqual(f("x " + "a1" * 20), f("x " + "b2" * 20))

    def test_short_hash_after_keyword_merges(self):
        self.assertEqual(f("PR 1057 head abc"), f("PR 1057 head def"))

    def test_plain_words_stay(self):
        self.assertNotEqual(f("unit foo"), f("unit bar"))
        self.assertNotEqual(f("defaced page"), f("decaded page"))  # long hex-letter words stay

    def test_source_and_kind_matter(self):
        self.assertNotEqual(f("PR 1"), f("PR 1", source="other"))
        self.assertNotEqual(f("PR 1"), f("PR 1", kind="other"))

    def test_shape(self):
        self.assertRegex(f("x"), r"^[0-9a-f]{64}$")
        self.assertEqual(f(""), fp.compute("sensor.merge", "past_due", None))


if __name__ == "__main__":
    unittest.main()
