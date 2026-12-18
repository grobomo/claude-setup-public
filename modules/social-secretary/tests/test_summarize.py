"""Tests for summarize.py (#191 phase 4).
Run: python3 -I modules/social-secretary/tests/test_summarize.py
A fake `claude` script logs each call, so no network and no real call."""
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

MOD = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(MOD))

FAKE = """#!/usr/bin/env python3
import json, os, sys
open(os.environ["CALL_LOG"], "a").write(json.dumps(sys.argv[1:]) + "\\n")
if os.environ.get("FAKE_FAIL"):
    sys.exit(1)
print(json.dumps({"result": json.dumps({"summary": "Doing well.", "topics": ["a", "b", "c", "d"]})}))
"""


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        t = self.t.name
        self.notes, self.state = os.path.join(t, "n"), os.path.join(t, "s")
        os.mkdir(self.notes)
        os.mkdir(self.state)
        Path(self.notes, "ann-fake.md").write_text("name: Ann Fake\n\n## 2026-12-01\nhi\n")
        Path(self.notes, "bo-fake.md").write_text("name: Bo Fake\n\n## 2026-12-02\nSECRET-BO\n")
        fake = Path(t, "claude")
        fake.write_text(FAKE)
        fake.chmod(0o755)
        self.log = os.path.join(t, "calls")
        Path(self.log).touch()
        os.environ.update(CALL_LOG=self.log, CLAUDE_BIN=str(fake),
                          SECRETARY_SUMMARY_BUDGET="2")
        os.environ.pop("FAKE_FAIL", None)
        import importlib
        import summarize
        self.S = importlib.reload(summarize)

    def tearDown(self):
        self.t.cleanup()

    def calls(self):
        return [json.loads(x) for x in Path(self.log).read_text().splitlines()]

    def test_call_shape_and_clean_result(self):
        code, out = self.S.summarize(self.notes, self.state, "ann-fake")
        self.assertEqual(code, 200)
        self.assertEqual(out["topics"], ["a", "b", "c"])
        a = self.calls()[0]
        self.assertEqual(a[a.index("--model") + 1], "haiku")
        self.assertEqual(a[a.index("--tools") + 1], "")

    def test_only_that_friends_file_is_sent(self):
        self.S.summarize(self.notes, self.state, "ann-fake")
        sent = json.dumps(self.calls())
        self.assertIn("Ann Fake", sent)
        self.assertNotIn("SECRET-BO", sent)
        self.assertNotIn("Bo Fake", sent)

    def test_cache_hit_makes_no_call(self):
        self.S.summarize(self.notes, self.state, "ann-fake")
        code, out = self.S.summarize(self.notes, self.state, "ann-fake")
        self.assertEqual((code, out["cached"]), (200, True))
        self.assertEqual(len(self.calls()), 1)

    def test_new_note_misses_the_cache(self):
        self.S.summarize(self.notes, self.state, "ann-fake")
        Path(self.notes, "ann-fake.md").write_text("name: Ann Fake\n\n## 2026-12-05\nnew\n")
        self.S.summarize(self.notes, self.state, "ann-fake")
        self.assertEqual(len(self.calls()), 2)
        st = json.loads(Path(self.state, "summaries.json").read_text())
        self.assertEqual(len(st["sum"]), 1)  # the old entry is gone

    def test_budget_stop(self):
        self.assertEqual(self.S.summarize(self.notes, self.state, "ann-fake")[0], 200)
        self.assertEqual(self.S.summarize(self.notes, self.state, "bo-fake")[0], 200)
        Path(self.notes, "ann-fake.md").write_text("name: Ann Fake\n\nchanged\n")
        code, out = self.S.summarize(self.notes, self.state, "ann-fake")
        self.assertEqual(code, 429)
        self.assertEqual(len(self.calls()), 2)
        # cached answers still work after the budget is used
        self.assertEqual(self.S.summarize(self.notes, self.state, "bo-fake")[0], 200)

    def test_budget_resets_next_day(self):
        self.S.summarize(self.notes, self.state, "ann-fake")
        p = Path(self.state, "summaries.json")
        st = json.loads(p.read_text())
        st["day"], st["runs"] = "2000-01-01", 99
        p.write_text(json.dumps(st))
        Path(self.notes, "ann-fake.md").write_text("name: Ann Fake\n\nchanged\n")
        self.assertEqual(self.S.summarize(self.notes, self.state, "ann-fake")[0], 200)

    def test_failed_call_counts_and_is_not_cached(self):
        os.environ["FAKE_FAIL"] = "1"
        self.assertEqual(self.S.summarize(self.notes, self.state, "ann-fake")[0], 502)
        self.assertEqual(json.loads(Path(self.state, "summaries.json").read_text())["runs"], 1)
        os.environ.pop("FAKE_FAIL")
        self.assertEqual(self.S.summarize(self.notes, self.state, "ann-fake")[0], 200)

    def test_bad_slug(self):
        with self.assertRaises(ValueError):
            self.S.summarize(self.notes, self.state, "../etc/passwd")
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()
