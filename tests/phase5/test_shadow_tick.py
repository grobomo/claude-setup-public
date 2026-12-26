"""Tests for modules/phase5/shadow_tick.py (#2150).
Run: python3 -I tests/phase5/test_shadow_tick.py
Env SHADOW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import ast
import contextlib
import importlib.util
import io
import json
import os
import sqlite3
import shutil
import tempfile
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("SHADOW_TICK_PATH", os.path.join(ROOT, "modules", "phase5", "shadow_tick.py"))
_dir = os.path.dirname(os.path.abspath(P))
spec = importlib.util.spec_from_file_location("shadow_tick", P)
st = importlib.util.module_from_spec(spec)
# a mutant copy lives elsewhere: its sibling modules come from the repo
st.__dict__["__file__"] = os.path.join(ROOT, "modules", "phase5", "shadow_tick.py")
spec.loader.exec_module(st)

NOW = int(time.time())
os.environ["PHASE5_SAMPLE_PCT"] = "100"  # old tests: every item (#3070)


def fake_ram(case):
    """Plenty of RAM by default, so a busy host cannot skip a test draft."""
    case.mem = 8000 * 1024
    orig = st.limiter.read_mem_kb
    st.limiter.read_mem_kb = lambda *a: case.mem
    case.addCleanup(setattr, st.limiter, "read_mem_kb", orig)


class FakeHub:
    """post() like HubClient; keeps everything by Idempotency-Key."""
    def __init__(self):
        self.by_key, self.writes = {}, []

    def get(self, path):
        return 200, {"cases": []}

    def post(self, path, body, key=None):
        self.writes.append(path)
        if key in self.by_key:
            return 200, self.by_key[key]
        self.by_key[key] = {"id": "t%d" % len(self.by_key), "path": path, "body": body}
        return 201, self.by_key[key]

    def count(self, path):
        return len({k for k, v in self.by_key.items() if v["path"] == path})


class SampleSkip(unittest.TestCase):  # #3070
    def test_tick_skips_an_unsampled_item(self):
        os.environ["PHASE5_SAMPLE_PCT"] = "30"  # item 7 in, item 1 out
        self.addCleanup(os.environ.__setitem__, "PHASE5_SAMPLE_PCT", "100")
        t = Tick("test_shadow_one_draft_one_row_no_gh")
        t.setUp()
        self.addCleanup(t.doCleanups)
        c = sqlite3.connect(t.db)
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 41 * 60))
        c.execute("INSERT INTO items VALUES(1,'k1','comment',6,'t','hi',?,'done','a reply','o/r',NULL)", (ts,))
        c.commit()
        c.close()
        t.switch("shadow")
        os.environ["PHASE5_DRAFT_MAX"] = "5"
        self.addCleanup(os.environ.pop, "PHASE5_DRAFT_MAX", None)
        t.tick()
        tasks = {x["task"] for x in st.ledger.ShadowOutbox(t.box).drafts()}
        self.assertEqual(tasks, {"item-7"})


class Tick(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.state = os.path.join(self.d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        self.db = os.path.join(self.d, "s.db")
        c = sqlite3.connect(self.db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT, issue INTEGER,"
                  " title TEXT, body TEXT, created TEXT, status TEXT, note TEXT, repo TEXT, closed_at TEXT)")
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 40 * 60))
        c.execute("INSERT INTO items VALUES(7,'k','comment',5,'t','hello',?, 'done','a reply','o/r',NULL)", (ts,))
        c.commit()
        c.close()
        self.box = os.path.join(self.d, "box")
        cmd = os.path.join(self.d, "draft")
        with open(cmd, "w") as f:
            f.write("#!/bin/sh\necho 'Thanks, done.'\n")
        os.chmod(cmd, 0o755)
        os.environ["PHASE5_DRAFT_CMD"] = cmd
        os.environ["REPLIES_SHADOW_CHECK"] = "true"  # claims gate has its own tests
        self.hub = FakeHub()
        fake_ram(self)

    def switch(self, word):
        with open(os.path.join(self.state, "cutover", "replies"), "w") as f:
            f.write(word + "\n")

    def tick(self):
        return st.tick(self.hub, self.db, self.box, NOW, self.state)

    def drafter(self, out):
        with open(os.environ["PHASE5_DRAFT_CMD"], "w") as f:
            f.write("#!/bin/sh\n%s\n" % out)

    def test_drafter_kind_is_kept_and_compared(self):  # #3005
        self.switch("shadow")
        self.drafter("printf 'ACTION: defer\\nlater\\n'")
        rows = self.tick()  # item 7: the manager replied
        self.assertEqual(rows[0]["class"], "differs")
        self.assertEqual(rows[0]["new"]["kind"], "defer")
        with open(os.path.join(self.box, os.listdir(self.box)[0])) as f:
            d = json.load(f)
        self.assertEqual((d["kind"], d["text"]), ("defer", "later"))

    def test_drafter_reply_kind_matches(self):  # #3005
        self.switch("shadow")
        self.drafter("printf 'ACTION: reply\\nDone.\\n'")
        self.assertEqual(self.tick()[0]["class"], "match")

    def counter(self, name, body="exit 0"):
        """A fake check: one line per call into NAME.calls, then BODY."""
        p = os.path.join(self.d, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\necho x >> %s.calls\n%s\n" % (p, body))
        os.chmod(p, 0o755)
        return p

    def calls(self, name):
        try:
            with open(os.path.join(self.d, name + ".calls")) as f:
                return len(f.readlines())
        except OSError:
            return 0

    def real_drafter(self, check_body="exit 0"):
        """The real tools/draft-shadow-reply with a fake claude (#3022)."""
        bindir = os.path.join(self.d, "bin")
        os.makedirs(bindir)
        with open(os.path.join(bindir, "claude"), "w") as f:
            f.write("#!/bin/sh\nprintf 'ACTION: reply\\nThanks, done.\\n'\n")
        os.chmod(os.path.join(bindir, "claude"), 0o755)
        env = {"PATH": bindir + ":" + os.environ.get("PATH", "/usr/bin:/bin"),
               "PHASE5_DRAFT_CMD": os.path.join(ROOT, "tools", "draft-shadow-reply"),
               "DRAFT_CHECK_CMD": self.counter("dcheck", check_body),
               "CHECK_TIMEOUT_S": "0.5",
               "REPLIES_SHADOW_CHECK": self.counter("ccheck"),
               "REPLIES_SHADOW_VERDICTS": os.path.join(self.d, "verdicts.json")}
        patch = mock.patch.dict(os.environ, env)
        patch.start()
        self.addCleanup(patch.stop)

    def test_drafter_checked_reply_gets_no_second_check(self):  # #3022
        self.switch("shadow")
        self.real_drafter()
        rows = self.tick()
        self.assertEqual(rows[0]["class"], "match")
        self.assertEqual((self.calls("dcheck"), self.calls("ccheck")), (1, 0))

    def test_drafter_check_timeout_still_checked_in_compare(self):  # #3022
        self.switch("shadow")
        self.real_drafter("sleep 3; exit 0")
        rows = self.tick()
        self.assertEqual(rows[0]["class"], "match")
        self.assertEqual((self.calls("dcheck"), self.calls("ccheck")), (1, 1))

    def test_drafter_unchecked_pass_still_checked_in_compare(self):  # #3031
        self.switch("shadow")
        self.real_drafter("echo 'unchecked: model down' >&2; exit 0")
        rows = self.tick()
        self.assertEqual(rows[0]["class"], "match")
        self.assertEqual((self.calls("dcheck"), self.calls("ccheck")), (1, 1))

    def test_old_does_nothing(self):
        self.switch("old")
        self.assertEqual(self.tick(), [])
        self.assertEqual(self.hub.writes, [])
        self.assertFalse(os.path.exists(self.box))

    def test_shadow_one_draft_one_row_no_gh(self):
        self.switch("shadow")
        rows = self.tick()
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["class"], "match")
        self.assertEqual(len(os.listdir(self.box)), 1)
        self.assertEqual(self.hub.count("/journal"), 1)
        self.assertEqual(self.hub.count("/tasks"), 1)
        # only hub routes were touched: no GitHub, no board
        self.assertTrue(set(self.hub.writes) <= {"/tasks", "/deadlines", "/journal", "/deadlines/t1/fire"})

    def _failing(self, body):
        cmd = os.environ["PHASE5_DRAFT_CMD"]
        with open(cmd, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.tick()
        return out.getvalue()

    def test_failed_draft_logs_key_and_reason(self):
        # #2694: the drafter's last stderr line, never the item text
        self.switch("shadow")
        out = self._failing("echo noise >&2; echo 'draft-shadow-reply: claude exit 3: boom' >&2; exit 1")
        self.assertIn("draft failed item-7 try 1: draft-shadow-reply: claude exit 3: boom", out)
        self.assertNotIn("hello", out)

    def test_draft_time_line_reaches_journal(self):
        # #2751: the drafter's "draft time" stderr line is logged with the key
        self.switch("shadow")
        cmd = os.path.join(self.d, "draft")
        with open(cmd, "w") as f:
            f.write("#!/bin/sh\necho 'draft time 12 s ok' >&2\necho Thanks\n")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.tick()
        self.assertIn("item-7 draft time 12 s ok", out.getvalue())

    def test_failed_draft_no_stderr(self):
        self.switch("shadow")
        out = self._failing("exit 4")
        self.assertIn("draft failed item-7 try 1: exit 4, no reason", out)

    def test_failed_draft_timeout(self):
        self.switch("shadow")
        old = st.DRAFT_CALL_TIMEOUT_S
        st.DRAFT_CALL_TIMEOUT_S = 1
        self.addCleanup(setattr, st, "DRAFT_CALL_TIMEOUT_S", old)
        out = self._failing("exec sleep 5")
        self.assertIn("draft failed item-7 try 1: timeout after 1 s", out)

    def test_replay_makes_nothing_new(self):
        self.switch("shadow")
        self.tick()
        self.tick()
        self.assertEqual(self.hub.count("/tasks"), 1)
        self.assertEqual(self.hub.count("/journal"), 1)
        self.assertEqual(len(os.listdir(self.box)), 1)


class Ration(unittest.TestCase):
    """Cost rule (#2158): cap per tick, two tries per failing item."""
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.state = os.path.join(self.d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        with open(os.path.join(self.state, "cutover", "replies"), "w") as f:
            f.write("shadow\n")
        self.db = os.path.join(self.d, "s.db")
        c = sqlite3.connect(self.db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT, issue INTEGER,"
                  " title TEXT, body TEXT, created TEXT, status TEXT, note TEXT, repo TEXT, closed_at TEXT)")
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 3 * 3600))
        for i in range(1, 6):
            c.execute("INSERT INTO items VALUES(?,'k','comment',5,'t','hello',?,'done','a reply','o/r',NULL)", (i, ts))
        c.commit()
        c.close()
        self.box = os.path.join(self.d, "box")
        self.log = os.path.join(self.d, "calls")
        self.cmd = os.path.join(self.d, "draft")
        os.environ["REPLIES_SHADOW_CHECK"] = "true"
        # ration logic at 3 per tick; the default (2) is checked in
        # tests/phase5/test_shadow_timeouts.py (#2696)
        os.environ["PHASE5_DRAFT_MAX"] = "3"
        self.addCleanup(os.environ.pop, "PHASE5_DRAFT_MAX", None)
        self.hub = FakeHub()
        fake_ram(self)

    def fake(self, ok):
        with open(self.cmd, "w") as f:
            f.write("#!/bin/sh\necho x >> %s\n%s\n" % (self.log, "echo draft" if ok else "exit 1"))
        os.chmod(self.cmd, 0o755)
        os.environ["PHASE5_DRAFT_CMD"] = self.cmd

    def calls(self):
        return len(open(self.log).read().split()) if os.path.exists(self.log) else 0

    def tick(self):
        return st.tick(self.hub, self.db, self.box, NOW, self.state)

    def fresh(self):
        """Items younger than MISSING_AFTER: no "missing" row yet, so a later
        tick may still draft them (#2691 skips items that have a row)."""
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 10 * 60))
        c = sqlite3.connect(self.db)
        c.execute("UPDATE items SET created=?", (ts,))
        c.commit()
        c.close()

    def test_cap_per_tick(self):
        self.fresh()
        self.fake(True)
        self.tick()
        self.assertEqual(self.calls(), 3)
        self.tick()
        self.assertEqual(self.calls(), 5)  # 2 left, the first 3 are done

    def test_cap_env(self):
        self.fake(True)
        os.environ["PHASE5_DRAFT_MAX"] = "1"
        self.addCleanup(os.environ.pop, "PHASE5_DRAFT_MAX", None)
        self.tick()
        self.assertEqual(self.calls(), 1)

    def test_cap_default_is_one(self):
        self.fake(True)
        os.environ.pop("PHASE5_DRAFT_MAX", None)
        self.tick()
        self.assertEqual(self.calls(), 1)

    def test_cap_bad_value_falls_back_to_one(self):
        self.fake(True)
        os.environ["PHASE5_DRAFT_MAX"] = "lots"
        self.tick()
        self.assertEqual(self.calls(), 1)

    def test_failing_item_two_tries_over_5_ticks(self):
        self.fresh()
        self.fake(False)
        for _ in range(5):
            self.tick()
        # 5 items x 2 tries = 10 calls at most, 3 per tick: ticks 1-4 use it up
        self.assertEqual(self.calls(), 10)
        self.assertEqual(len(os.listdir(self.box)) if os.path.isdir(self.box) else 0, 0)

    def test_killed_tick_still_counts_the_try(self):
        self.fresh()
        for n in range(st.MAX_TRIES + 1):
            pid = os.fork()
            if pid == 0:
                st.make_draft = lambda text, *a: os._exit(9)
                try:
                    st.tick(self.hub, self.db, self.box, NOW, self.state)
                finally:
                    os._exit(0)
            os.waitpid(pid, 0)
        self.fake(True)
        self.tick()
        # oldest first, same age: lowest id first (#3057).
        # item 1 died twice (never drafted again); item 2 once
        self.assertEqual(self.calls(), 3)
        self.assertEqual(self.draft_count(), 3)
        self.assertEqual(st._read_tries(st._tries_path(self.box)).get('item-1'), 2)

    def draft_count(self):
        return len(os.listdir(self.box)) if os.path.isdir(self.box) else 0

    def test_low_ram_skips_no_try_row_kept(self):
        import contextlib
        import io
        self.fake(True)
        self.mem = 100 * 1024
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rows = self.tick()
        self.assertEqual(self.calls(), 0)
        self.assertEqual(out.getvalue().count("draft skipped: free RAM 100 MB under 700 MB"), 1)
        self.assertEqual(st._read_tries(st._tries_path(self.box)), {})
        self.assertEqual(len(rows), 5)  # counted rows, not clean

    def test_enough_ram_drafts(self):
        self.fake(True)
        self.mem = 2000 * 1024
        self.tick()
        self.assertEqual(self.calls(), 3)

    def test_unreadable_meminfo_drafts(self):
        self.fake(True)
        self.mem = None
        self.tick()
        self.assertEqual(self.calls(), 3)


class CheckNotes(unittest.TestCase):  # #3131
    def reason(self, err):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        p = os.path.join(d, "drafter")
        with open(p, "w") as f:
            f.write("#!/bin/sh\necho draft\n" + err + "\n")
        os.chmod(p, 0o755)
        old = os.environ.get("PHASE5_DRAFT_CMD")
        os.environ["PHASE5_DRAFT_CMD"] = p
        try:
            return st.draft_or_reason("x")
        finally:
            if old is None:
                del os.environ["PHASE5_DRAFT_CMD"]
            else:
                os.environ["PHASE5_DRAFT_CMD"] = old

    def test_unchecked_surfaces(self):
        d, why = self.reason("echo 'check unchecked, verdict not kept: unchecked: x' >&2; echo noise >&2")
        self.assertEqual(d, "draft")
        self.assertTrue(why.startswith("check unchecked"), why)

    def test_timeout_still_surfaces(self):
        d, why = self.reason("echo 'check timeout after 5 s, draft not checked' >&2")
        self.assertTrue(why.startswith("check timeout after"), why)

    def test_crashed_surfaces_and_clean_has_none(self):
        self.assertTrue(self.reason("echo 'check crashed exit 2, verdict not kept' >&2")[1].startswith("check crashed"))
        self.assertIsNone(self.reason("echo 'draft time 3 s' >&2")[1])


class Kinds(unittest.TestCase):  # #3223
    def mk(self):
        t = Tick("test_shadow_one_draft_one_row_no_gh")
        t.setUp()
        self.addCleanup(t.doCleanups)
        c = sqlite3.connect(t.db)
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 40 * 60))
        for i, k in ((8, "chat"), (9, "p0")):
            c.execute("INSERT INTO items VALUES(?,'k',?,5,'t','hi',?,'open',NULL,'o/r',NULL)", (i, k, ts))
        c.commit()
        c.close()
        t.switch("shadow")
        return t

    def test_read_items_skips_p0(self):
        t = self.mk()
        ids = sorted(i["id"] for i, _ in st.read_items(t.db, NOW))
        self.assertEqual(ids, [7, 8])

    def test_p0_gets_no_task_and_no_draft(self):
        t = self.mk()
        t.tick()
        self.assertNotIn("reply-9", t.hub.by_key)
        self.assertIn("reply-7", t.hub.by_key)
        self.assertNotIn("item-9", {x["task"] for x in st.ledger.ShadowOutbox(t.box).drafts()})

    def test_shadow_kinds_match_ingest(self):
        with open(os.path.join(ROOT, "modules", "ingest", "ingest.py")) as f:
            tree = ast.parse(f.read())
        kinds = [ast.literal_eval(n.value) for n in tree.body
                 if isinstance(n, ast.Assign)
                 and any(getattr(t, "id", "") == "KINDS" for t in n.targets)][0]
        self.assertEqual(set(st.SHADOW_KINDS) - {"chat"}, set(kinds))


if __name__ == "__main__":
    unittest.main()
