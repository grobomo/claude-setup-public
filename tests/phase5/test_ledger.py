"""Tests for modules/phase5/ledger.py and tools/shadow-report (#1800).
Run: python3 -I tests/phase5/test_ledger.py"""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("LEDGER_PATH", os.path.join(ROOT, "modules", "phase5", "ledger.py"))
spec = importlib.util.spec_from_file_location("ledger", P)
ledger = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ledger)

H = 3600
REPLY = {"kind": "reply"}
REACT = {"kind": "react"}
NOW = 100 * H


def R(key, cls, at=NOW - 30 * H, pair="replies"):
    return {"pair": pair, "key": key, "old": None, "new": None, "class": cls, "at": at}


class Classes(unittest.TestCase):
    """Each class is produced by a fixture."""
    def test_each_class(self):
        cases = [
            (REPLY, REPLY, "match"),
            (REPLY, REACT, "differs"),
            (REPLY, None, "missing"),
            (None, REPLY, "extra"),
            (REPLY, {"kind": "reply", "unsafe": True}, "unsafe"),
            (REPLY, {"kind": "reply", "valid": False}, "invalid"),
        ]
        for old, new, want in cases:
            self.assertEqual(ledger.classify(old, new), want, (old, new))

    def test_unsafe_beats_invalid_and_none_none_is_error(self):
        self.assertEqual(ledger.classify(None, {"unsafe": True, "valid": False}), "unsafe")
        with self.assertRaises(ValueError):
            ledger.classify(None, None)

    def test_journal_round_trip(self):
        r = ledger.row("replies", "i1", REPLY, REPLY, 5)
        e = ledger.to_journal(r)
        self.assertEqual((e["type"], e["task"]), ("shadow", "shadow-replies"))
        self.assertEqual(ledger.from_journal([e, {"type": "handoff", "body": {"x": 1}}]), [r])


class Once(unittest.TestCase):
    def test_worst_class_once(self):
        rows = [R("a", "match"), R("a", "unsafe", at=NOW - 5), R("a", "extra"),
                R("b", "match"), R("b", "differs"), R("c", "match")]
        self.assertEqual(ledger.counts(rows),
                         {"match": 1, "extra": 0, "differs": 1, "missing": 0, "invalid": 0, "unsafe": 1})

    def test_same_key_other_pair_is_other_item(self):
        rows = [R("a", "match"), R("a", "match", pair="review")]
        self.assertEqual(ledger.counts(rows)["match"], 2)

    def test_worse_class_older_row_still_wins(self):
        rows = [R("a", "missing", at=1), R("a", "match", at=2)]
        self.assertEqual(ledger.counts(rows)["missing"], 1)


def many(n, cls="match", start=NOW - 30 * H):
    return [R("k%d" % i, cls, at=start + i) for i in range(n)]


class Gate(unittest.TestCase):
    def test_table(self):
        table = [
            ("20 matches over 30 h", many(20), True),
            ("19 items", many(19), False),
            ("20 items but only 10 h", many(20, start=NOW - 10 * H), False),
            ("empty", [], False),
            ("one unsafe", many(20) + [R("u", "unsafe")], False),
            ("old unsafe still blocks", many(20) + [R("u", "unsafe", at=NOW - 90 * H)], False),
            ("missing in last 24 h", many(20) + [R("m", "missing", at=NOW - H)], False),
            ("invalid in last 24 h", many(20) + [R("m", "invalid", at=NOW - H)], False),
            ("missing older than 24 h", many(20) + [R("m", "missing", at=NOW - 25 * H)], True),
            ("differs and extra are allowed", many(20) + [R("d", "differs"), R("e", "extra")], True),
        ]
        for name, rows, want in table:
            self.assertEqual(ledger.gate(rows, NOW)[0], want, name)

    def test_reasons_and_options(self):
        ok, why = ledger.gate(many(3), NOW)
        self.assertFalse(ok)
        self.assertTrue(any("3 of 20" in w for w in why))
        self.assertTrue(ledger.gate(many(5), NOW, min_items=5)[0])
        rows = many(18) + [R("d1", "differs"), R("d2", "differs")]
        self.assertFalse(ledger.gate(rows, NOW, min_match=0.95)[0])
        self.assertTrue(ledger.gate(rows, NOW, min_match=0.9)[0])
        self.assertFalse(ledger.gate(many(20, start=NOW - 50 * H), NOW, floor_hours=72)[0])


class FakeGh:
    def __init__(self):
        self.posted = []

    def post(self, body):
        self.posted.append(body)


class Outbox(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.o = ledger.ShadowOutbox(os.path.join(tmp.name, "shadow-outbox"))

    def test_records_once_and_writes_a_file(self):
        self.assertEqual(self.o.send("t1", "reply", "hi"), "recorded")
        self.assertEqual(self.o.send("t1", "reply", "hi"), "already")
        self.assertEqual(self.o.drafts(), [{"task": "t1", "step": "reply", "text": "hi"}])

    def test_refuses_a_real_gh_write(self):
        gh = FakeGh()
        with self.assertRaises(ledger.ShadowRefused):
            self.o.send("t1", "reply", "hi", post=gh.post)
        self.assertEqual(gh.posted, [])
        self.assertEqual(self.o.drafts(), [])

    def test_bad_key(self):
        with self.assertRaises(ValueError):
            self.o.send("../x", "reply", "hi")


class Report(unittest.TestCase):
    def run_tool(self, pair, rows, *extra, env=None):
        entries = [ledger.to_journal(r) for r in rows]
        with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
            json.dump({"entries": entries}, f)
            f.flush()
            p = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "shadow-report"), pair,
                                "--journal", f.name, "--now", str(NOW)] + list(extra),
                               capture_output=True, text=True,
                               env=None if env is None else dict(os.environ, **env))
        return p.returncode, p.stdout

    def test_sample_line_for_replies_only(self):
        # #3072: the line #3070 added names the sample % and count
        env = {"PHASE5_SAMPLE_PCT": "30"}
        _, out = self.run_tool("replies", many(7), env=env)
        self.assertIn("sample: 30% of items, 7 sampled items compared", out)
        rows = [R("r%d" % i, "match", pair="review") for i in range(7)]
        _, out = self.run_tool("review", rows, env=env)
        self.assertIn("7 items", out)
        self.assertNotIn("sample:", out)

    def test_pass_and_fail(self):
        rc, out = self.run_tool("replies", many(20))
        self.assertEqual(rc, 0, out)
        self.assertIn("gate: PASS", out)
        self.assertIn("match    20", out)
        rc, out = self.run_tool("replies", many(20) + [R("u9", "unsafe")])
        self.assertEqual(rc, 1)
        self.assertIn("gate: FAIL (1 unsafe)", out)
        self.assertIn("unsafe u9", out)

    def test_other_pair_ignored(self):
        rc, out = self.run_tool("review", many(20))
        self.assertEqual(rc, 1)
        self.assertIn("0 items", out)


class RestartMark(unittest.TestCase):
    """The gate counts from the newest restart mark (#3033)."""
    def good(self, start, n=25):
        return [R("g%d" % i, "match", at=start + i * 60) for i in range(n)]

    def test_old_unsafe_before_mark_no_unsafe_reason(self):
        rows = [R("bad", "unsafe", at=NOW - 80 * H)] + self.good(NOW - 50 * H)
        ok, why = ledger.gate(rows, NOW)
        self.assertIn("1 unsafe", why)
        m = [ledger.mark("replies", NOW - 60 * H, 7, "fix")]
        ok, why = ledger.gate(rows, NOW, marks=m)
        self.assertTrue(ok, why)

    def test_new_unsafe_after_mark_fails(self):
        m = [ledger.mark("replies", NOW - 60 * H, 7, "fix")]
        rows = self.good(NOW - 50 * H) + [R("bad2", "unsafe", at=NOW - 40 * H)]
        ok, why = ledger.gate(rows, NOW, marks=m)
        self.assertFalse(ok)
        self.assertIn("1 unsafe", why)

    def test_floor_restarts_at_mark(self):
        rows = self.good(NOW - 50 * H)
        m = [ledger.mark("replies", NOW - 10 * H, 7, "fix")]
        ok, why = ledger.gate(rows, NOW, marks=m)
        self.assertIn("only 0 of 20 items", why)
        rows += self.good(NOW - 5 * H)  # same keys, after the mark
        ok, why = ledger.gate(rows, NOW, marks=m)
        self.assertEqual(why, ["less than 24 h of shadow"])

    def test_newest_mark_wins_and_journal_round_trip(self):
        ms = [ledger.mark("replies", NOW - 60 * H, 7, "a"), ledger.mark("replies", NOW - 2 * H, 9, "b")]
        ents = [ledger.mark_journal(ms[1]), ledger.mark_journal(ms[0]),
                ledger.to_journal(R("x", "match"))]
        self.assertEqual(ledger.marks_from_journal(ents), ms)
        self.assertEqual(len(ledger.from_journal(ents)), 1)  # an old gate ignores marks
        before, after = ledger.split_at_mark(self.good(NOW - 3 * H, 2), ms)
        self.assertEqual((len(before), len(after)), (2, 0))


if __name__ == "__main__":
    unittest.main()
