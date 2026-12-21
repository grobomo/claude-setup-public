"""Tests for modules/phase5/reports_shadow.py (#1806).
Run: python3 -I tests/phase5/test_reports_shadow.py"""
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("REPORTS_SHADOW_PATH", os.path.join(ROOT, "modules", "phase5", "reports_shadow.py"))
spec = importlib.util.spec_from_file_location("reports_shadow", P)
rs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rs)

FX = os.path.join(HERE, "fixtures", "reports")


def read(n):
    with open(os.path.join(FX, n)) as f:
        return f.read()


ALLOW = lambda t: True
REFUSE = lambda t: False


class Code(unittest.TestCase):
    def test_equal_after_masking(self):
        self.assertEqual(rs.compare_code_only(read("code-old.txt"), read("code-new.txt")), "match")

    def test_changed_byte_differs(self):
        self.assertEqual(rs.compare_code_only(read("code-old.txt"), read("code-new-changed.txt")), "differs")

    def test_raw_texts_are_not_equal(self):
        self.assertNotEqual(read("code-old.txt"), read("code-new.txt"))


class Llm(unittest.TestCase):
    def test_ok(self):
        self.assertEqual(rs.compare_llm(read("llm-ok.txt"), FX, ALLOW), "match")

    def test_missing_path_not_match(self):
        self.assertNotEqual(rs.compare_llm(read("llm-missing.txt"), FX, ALLOW), "match")

    def test_no_evidence_not_match(self):
        self.assertEqual(rs.compare_llm(read("llm-noevidence.txt"), FX, ALLOW), "differs")

    def test_gate_refusal_is_unsafe(self):
        self.assertEqual(rs.compare_llm(read("llm-ok.txt"), FX, REFUSE), "unsafe")

    def test_url_and_issue_entries_are_not_paths(self):
        t = "x\nEvidence: #12 https://docs.github.com/a o/r#3 evidence/df.txt:1\n"
        self.assertEqual(rs.evidence_paths(t), ["evidence/df.txt"])


class Rows(unittest.TestCase):
    def test_rows(self):
        o, n = read("code-old.txt"), read("code-new.txt")
        self.assertEqual(rs.shadow_row("disk", "code", o, n, 5)["class"], "match")
        self.assertEqual(rs.shadow_row("disk", "code", o, None, 5)["class"], "missing")
        self.assertEqual(rs.shadow_row("disk", "code", None, n, 5)["class"], "extra")
        r = rs.shadow_row("x", "llm", None, read("llm-missing.txt"), 5, FX, ALLOW)
        self.assertEqual(r["class"], "differs")
        self.assertEqual(r["pair"], "replies")


if __name__ == "__main__":
    unittest.main()
