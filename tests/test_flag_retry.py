"""Tests for tools/flag_retry.py (#1325).
Run: python3 -I tests/test_flag_retry.py
"""
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import flag_retry as fr  # noqa: E402


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.p = os.path.join(self.d.name, "s.json")

    def tearDown(self):
        self.d.cleanup()

    def test_transient_true(self):
        for t in ["request timed out", "Timeout calling x",
                  "rate limit hit", "got 429", "gh 502 bad gateway",
                  "GitHub returned 503", "HTTP 500", "504 from gh",
                  "merge conflict in file"]:
            self.assertTrue(fr.is_transient(t), t)

    def test_transient_false(self):
        for t in ["needs a decision", "missing secret", "",
                  "port 5000 busy", None]:
            self.assertFalse(fr.is_transient(t), t)

    def test_due_after_wait(self):
        fr.record(self.p, 7, 1000)
        self.assertEqual(fr.due(self.p, 1000 + 29 * 60), [])
        self.assertEqual(fr.due(self.p, 1000 + 30 * 60), [7])

    def test_first_flag_only(self):
        fr.record(self.p, 7, 1000)
        fr.record(self.p, 7, 5000)
        self.assertEqual(fr.due(self.p, 1000 + 1800), [7])

    def test_retried_never_due_no_loop(self):
        fr.record(self.p, 7, 1000)
        fr.mark_retried(self.p, 7)
        self.assertEqual(fr.due(self.p, 99999), [])
        fr.record(self.p, 7, 2000)
        self.assertEqual(fr.due(self.p, 99999), [])

    def test_corrupt_or_missing(self):
        self.assertEqual(fr.due(self.p, 1), [])
        open(self.p, "w").write("{not json")
        self.assertEqual(fr.due(self.p, 1), [])
        fr.record(self.p, 3, 0)
        self.assertEqual(fr.due(self.p, 1800), [3])

    def test_mode_0600(self):
        fr.record(self.p, 1, 0)
        self.assertEqual(os.stat(self.p).st_mode & 0o777, 0o600)


if __name__ == "__main__":
    unittest.main()
