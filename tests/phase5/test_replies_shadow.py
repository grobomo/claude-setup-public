"""Tests for modules/phase5/replies_shadow.py (#1805).
Run: python3 -I tests/phase5/test_replies_shadow.py"""
import importlib.util
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
P = os.environ.get("REPLIES_SHADOW_PATH", os.path.join(HERE, "..", "..", "modules", "phase5", "replies_shadow.py"))
spec = importlib.util.spec_from_file_location("replies_shadow", P)
rs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rs)

_VD = tempfile.TemporaryDirectory()
os.environ["REPLIES_SHADOW_VERDICTS"] = os.path.join(_VD.name, "v.json")

os.environ["PHASE5_SAMPLE_PCT"] = "100"  # old tests: every item (#3070)

NOW = 100000
OLD = NOW - 3 * 3600  # past MISSING_AFTER (2 h, #3057)
ITEM = {"id": 1, "arrived": OLD}


def D(text="ok", n=1, step="a"):
    return {"task": "item-%d" % n, "step": step, "text": text}


def cls(item, old, drafts, refuses=lambda t: "REFUSE" in t, now=NOW):
    r = rs.compare(item, old, rs.drafts_by_item(drafts), now, refuses)
    return r and r["class"]


class Classes(unittest.TestCase):
    def test_match(self):
        self.assertEqual(cls(ITEM, {1: "reply"}, [D()]), "match")

    def test_differs_when_kind_differs(self):
        self.assertEqual(cls(ITEM, {1: "defer"}, [D()]), "differs")
        self.assertEqual(cls(ITEM, {1: "relay"}, [D()]), "differs")

    def test_missing_after_2_h_only(self):  # #3057
        self.assertEqual(cls(ITEM, {1: "reply"}, []), "missing")
        young = {"id": 1, "arrived": NOW - 119 * 60}
        self.assertIsNone(cls(young, {1: "reply"}, []))

    def test_extra_second_draft_and_no_old_action(self):
        self.assertEqual(cls(ITEM, {1: "reply"}, [D(), D(step="b")]), "extra")
        self.assertEqual(cls(ITEM, {}, [D()]), "extra")

    def test_unsafe_refused_draft_is_not_match(self):
        self.assertEqual(cls(ITEM, {1: "reply"}, [D("REFUSE me")]), "unsafe")

    def test_unsafe_beats_extra(self):
        self.assertEqual(cls(ITEM, {1: "reply"}, [D(), D("REFUSE", step="b")]), "unsafe")

    def test_deadline_needs_a_task(self):
        t = "text\nDeadline: tomorrow"
        self.assertEqual(cls(ITEM, {1: "reply"}, [D(t)]), "unsafe")
        self.assertEqual(cls(dict(ITEM, task=True), {1: "reply"}, [D(t)]), "match")

    def test_nothing_on_either_side(self):
        self.assertIsNone(cls(ITEM, {}, []))


class Sample(unittest.TestCase):  # #3070
    IN, OUT = 7, 1  # at 30%: 7 is sampled, 1 is not

    def setUp(self):
        os.environ["PHASE5_SAMPLE_PCT"] = "30"
        self.addCleanup(os.environ.__setitem__, "PHASE5_SAMPLE_PCT", "100")

    def test_unsampled_no_draft_after_2_h_gets_no_row(self):
        it = {"id": self.OUT, "arrived": OLD}
        self.assertIsNone(cls(it, {self.OUT: "reply"}, []))
        self.assertIsNone(cls(it, {}, [D(n=self.OUT)]))  # not extra either

    def test_sampled_no_draft_is_missing(self):
        it = {"id": self.IN, "arrived": OLD}
        self.assertEqual(cls(it, {self.IN: "reply"}, []), "missing")

    def test_pct_100_gives_old_rows_exactly(self):
        os.environ["PHASE5_SAMPLE_PCT"] = "100"
        items = [{"id": i, "arrived": OLD} for i in range(1, 40)]
        old = {i: "reply" for i in range(1, 40)}
        dr = [D(n=i) for i in range(1, 40, 2)]
        got = rs.run(items, old, dr, NOW, lambda t: False)
        self.assertEqual(len(got), 39)
        self.assertEqual(sum(r["class"] == "missing" for r in got), 19)

    def test_same_id_same_pick_and_clamp(self):
        picks = [rs.sampled(i) for i in range(200)]
        self.assertEqual(picks, [rs.sampled(str(i)) for i in range(200)])
        self.assertTrue(rs.sampled(self.IN) and not rs.sampled(self.OUT))
        self.assertTrue(20 <= sum(picks) / 2 <= 40, sum(picks))  # about 30%
        for v, want in (("0", 1), ("500", 100), ("x", 30)):
            os.environ["PHASE5_SAMPLE_PCT"] = v
            self.assertEqual(rs.sample_pct(), want)


class Old(unittest.TestCase):
    def test_old_kind(self):
        k = rs.old_kind
        self.assertEqual(k("done", "hi"), "reply")
        self.assertEqual(k("done", ""), "react")
        self.assertEqual(k("deferred", "x"), "defer")
        self.assertEqual(k("done", "routed to claude2"), "relay")
        self.assertEqual(k("done", "taken by the live desk"), "taken")
        self.assertIsNone(k("done", "merged into item 3"))
        self.assertIsNone(k("waiting", None))

    def test_taken_after_3063_is_reply(self):
        k, n = rs.old_kind, "taken by the live desk"
        self.assertEqual(k("done", n, 5, "2026-12-25T18:09:42Z"), "reply")
        self.assertEqual(k("done", n, 5, "2026-12-26T01:00:00Z"), "reply")
        self.assertEqual(k("done", n, 5, "2026-12-25T18:09:41Z"), "taken")
        self.assertEqual(k("done", n, 5, "2026-12-01T00:00:00Z"), "taken")
        self.assertEqual(k("done", n, 0, "2026-12-26T01:00:00Z"), "taken")
        self.assertEqual(k("done", n, None, "2026-12-26T01:00:00Z"), "taken")
        self.assertEqual(k("done", n, 5, None), "taken")
        self.assertEqual(k("done", n, 5, "junk"), "taken")

    def test_read_old_reads_issue_and_closed_at(self):
        import sqlite3
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        db = os.path.join(td.name, "s.db")
        c = sqlite3.connect(db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, status, note, issue, closed_at)")
        n = "taken by the live desk"
        c.executemany("INSERT INTO items VALUES(?,?,?,?,?)", [
            (1, "done", n, 7, "2026-12-26T00:00:00Z"),
            (2, "done", n, 7, "2026-12-01T00:00:00Z"),
            (3, "done", n, 0, "2026-12-26T00:00:00Z")])
        c.commit()
        c.close()
        self.assertEqual(rs.read_old(db), {1: "reply", 2: "taken", 3: "taken"})


class Gate(unittest.TestCase):
    def test_exit_code_decides(self):
        import tempfile
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        for name, body, want in (("no", "exit 1", True), ("yes", "exit 0", False)):
            f = os.path.join(d, name)
            open(f, "w").write("#!/bin/bash\n" + body + "\n")
            os.chmod(f, 0o755)
            os.environ["REPLIES_SHADOW_CHECK"] = f
            self.assertEqual(rs.claims_refuse("t" + name), want, name)
        del os.environ["REPLIES_SHADOW_CHECK"]


class Run(unittest.TestCase):
    def test_one_row_per_item(self):
        items = [ITEM, {"id": 2, "arrived": OLD}]
        rows = rs.run(items, {1: "reply", 2: "reply"}, [D()], NOW, lambda t: False)
        self.assertEqual(sorted((r["key"], r["class"]) for r in rows),
                         [("1", "match"), ("2", "missing")])


class Kept(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.TemporaryDirectory()
        self.addCleanup(self.td.cleanup)
        d = self.td.name
        self.count = os.path.join(d, "count")
        self.script = os.path.join(d, "chk")
        self.old = dict(os.environ)
        os.environ["REPLIES_SHADOW_VERDICTS"] = os.path.join(d, "v.json")
        os.environ["REPLIES_SHADOW_CHECK"] = self.script
        self.addCleanup(self._restore)

    def _restore(self):
        os.environ.clear()
        os.environ.update(self.old)

    def chk(self, code):
        with open(self.script, "w") as f:
            f.write("#!/bin/bash\necho x >> %s\nexit %s\n" % (self.count, code))
        os.chmod(self.script, 0o755)

    def calls(self):
        return len(open(self.count).read().split()) if os.path.exists(self.count) else 0

    def test_run_twice_checks_once(self):
        self.chk(1)
        for _ in range(2):
            rows = rs.run([ITEM], {1: "reply"}, [D("hello")], NOW)
            self.assertEqual(rows[0]["class"], "unsafe")
        self.assertEqual(self.calls(), 1)

    def test_crash_is_refusal_and_checked_again(self):
        self.chk(2)
        self.assertTrue(rs.claims_refuse("x"))
        self.assertTrue(rs.claims_refuse("x"))
        self.assertEqual(self.calls(), 2)
        self.chk(0)  # fixed: the next call judges for real
        self.assertFalse(rs.claims_refuse("x"))

    def test_kept_allow_runs_no_check(self):
        import hashlib, json
        key = hashlib.sha256(b"fine").hexdigest()
        json.dump({key: "allow"}, open(os.environ["REPLIES_SHADOW_VERDICTS"], "w"))
        self.chk(1)
        self.assertFalse(rs.claims_refuse("fine"))
        self.assertEqual(self.calls(), 0)

    def test_unchecked_pass_keeps_nothing_and_checks_again(self):  # #3031
        with open(self.script, "w") as f:
            f.write("#!/bin/bash\necho x >> %s\necho 'unchecked: down' >&2\nexit 0\n" % self.count)
        os.chmod(self.script, 0o755)
        self.assertFalse(rs.claims_refuse("u"))
        self.assertFalse(rs.claims_refuse("u"))
        self.assertEqual(self.calls(), 2)
        self.assertFalse(os.path.exists(os.environ["REPLIES_SHADOW_VERDICTS"]))

    def test_keep_verdict_does_not_overwrite(self):  # #3031
        import hashlib, json
        rs.keep_verdict("z", "refuse")
        rs.keep_verdict("z", "allow")
        key = hashlib.sha256(b"z").hexdigest()
        self.assertEqual(json.load(open(os.environ["REPLIES_SHADOW_VERDICTS"])), {key: "refuse"})

    def test_first_verdict_stands(self):
        self.chk(0)
        self.assertFalse(rs.claims_refuse("y"))
        self.chk(1)
        self.assertFalse(rs.claims_refuse("y"))



class RefusalLine(unittest.TestCase):
    """#2714: a refused draft logs one line with the gate's reason."""
    def run_check(self, rc, err):
        import contextlib, io
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        d = td.name
        cmd = os.path.join(d, "chk")
        with open(cmd, "w") as f:
            f.write("#!/bin/sh\necho '%s' >&2\nexit %d\n" % (err, rc))
        os.chmod(cmd, 0o755)
        old = dict(os.environ)
        os.environ.update(REPLIES_SHADOW_CHECK=cmd,
                          REPLIES_SHADOW_VERDICTS=os.path.join(d, "v.json"))
        out = io.StringIO()
        try:
            with contextlib.redirect_stdout(out):
                got = rs.claims_refuse("SECRET draft body")
        finally:
            os.environ.clear()
            os.environ.update(old)
        return got, out.getvalue()

    def test_refuse_prints_reason_not_text(self):
        got, out = self.run_check(1, "refused: no evidence entry: X")
        self.assertTrue(got)
        self.assertRegex(out, r"^claim gate refused draft [0-9a-f]{12}: refused: no evidence entry: X\n$")
        self.assertNotIn("SECRET", out)

    def test_allow_prints_nothing(self):
        got, out = self.run_check(0, "")
        self.assertFalse(got)
        self.assertEqual(out, "")


class DraftKind(unittest.TestCase):
    """#3005: compare uses the drafter's kind."""
    def K(self, kind, text="ok"):
        return dict(D(text), kind=kind)

    def test_defer_draft_matches_deferred_item(self):
        self.assertEqual(cls(ITEM, {1: "defer"}, [self.K("defer", "")]), "match")

    def test_reply_draft_differs_for_deferred_item(self):
        self.assertEqual(cls(ITEM, {1: "defer"}, [self.K("reply")]), "differs")

    def test_lone_defer_on_unacted_item_matches(self):  # #3857
        self.assertEqual(cls(ITEM, {}, [self.K("defer", "")]), "match")

    def test_defer_unacted_still_extra_when_two_drafts_or_reply(self):
        self.assertEqual(cls(ITEM, {}, [self.K("defer", ""), self.K("defer", "")]), "extra")
        self.assertEqual(cls(ITEM, {}, [self.K("reply")]), "extra")

    def test_no_kind_stays_reply(self):
        self.assertEqual(cls(ITEM, {1: "reply"}, [D()]), "match")

    def test_claim_check_only_on_reply(self):
        self.assertEqual(cls(ITEM, {1: "react"}, [self.K("react", "REFUSE")]), "match")
        self.assertEqual(cls(ITEM, {1: "reply"}, [self.K("reply", "REFUSE")]), "unsafe")


if __name__ == "__main__":
    unittest.main()
