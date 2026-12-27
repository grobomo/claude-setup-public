"""Tests for modules/phase5/events_export.py and tools/phase5-export-events (#2151).
Run: python3 -I tests/phase5/test_events_export.py"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "phase5"))
import events_export as x  # noqa: E402
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
EXPORT = os.path.join(ROOT, "tools", "phase5-export-events")
MEASURE = os.path.join(ROOT, "tools", "phase5-measure")
DAY = 86400
T0 = 1700000000  # a multiple of 20, so the log timestamps are exact


def iso(t):
    import time
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


def seed(d):
    """4 days after the flip, 21 replies a day, 60 s each; day 3 has no pain."""
    entries, log, n = [], [], 0

    def j(typ, at, body):
        entries.append({"id": "j%d" % len(entries), "task": "phase5-events", "type": typ,
                        "agent": "t", "at": at, "body": body})
    j("switch_flip", T0, {"pair": "replies", "word": "new"})
    entries.append({"id": "other", "task": "wake", "type": "wake", "agent": "t", "at": T0, "body": {}})
    for day in range(1, 4):
        for i in range(21):
            n += 1
            t = T0 + day * DAY - DAY // 2 + i * 600
            log.append("%s routed item c%d (comment) on #5 to claude1" % (iso(t), n))
            j("reply_sent", t + 60, {"key": "c%d" % n})
    j("user_wait", T0 + DAY, {"item": "u1"})
    j("user_done", T0 + DAY + 600, {"item": "u1"})
    j("break_glass", T0 + 10, {"pair": "builds"})  # other pair: not a reason for replies
    p = os.path.join(d, "journal.json")
    json.dump({"entries": entries}, open(p, "w"))
    lp = os.path.join(d, "secretary-routed.log")
    open(lp, "w").write("\n".join(log) + "\nnot a routed line\n")
    return p, lp


def run(*a, env=None):
    # Never read the host's state: default STATE_DIR/BOARD_CONFIG to a
    # throwaway dir (#2293); callers may override.
    tmp = tempfile.mkdtemp()
    try:
        e = dict(os.environ, STATE_DIR=tmp, BOARD_CONFIG=os.path.join(tmp, "none.env"))
        e.update(env or {})
        return subprocess.run(["bash"] + list(a), capture_output=True, text=True, env=e)
    finally:
        shutil.rmtree(tmp, True)


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.j, self.l = seed(self.d)
        self.out = os.path.join(self.d, "state", "phase5-events.jsonl")

    db = None

    def export(self):
        r = run(EXPORT, "--journal", self.j, "--log", self.l, "--out", self.out,
                "--db", self.db or os.path.join(self.d, "no.db"))
        self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def kinds(self):
        c = {}
        for l in open(self.out):
            k = json.loads(l)["type"]
            c[k] = c.get(k, 0) + 1
        return c

    def test_counts(self):
        self.export()
        self.assertEqual(self.kinds(), {"msg_in": 63, "reply_sent": 63, "switch_flip": 1,
                                        "user_wait": 1, "user_done": 1, "break_glass": 1})

    def test_rerun_no_duplicates(self):
        self.export()
        first = open(self.out).read()
        r = self.export()
        self.assertEqual(open(self.out).read(), first)
        self.assertIn("130 events", r.stdout)

    def test_new_rows_added_old_kept(self):
        self.export()
        open(self.l, "a").write("%s routed item cX (comment) on #5 to w\n" % iso(T0 + 5 * DAY))
        self.export()
        self.assertEqual(self.kinds()["msg_in"], 64)

    def test_measure_reads_it_with_default_path(self):
        self.export()
        r = run(MEASURE, "--clean", "replies", "--now", str(T0 + 3 * DAY), env={"PHASE5_EVENTS": self.out})
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("replies: 3 clean in a row, DONE", r.stdout)
        r = run(MEASURE, "--targets", "--now", str(T0 + 3 * DAY - 600), env={"PHASE5_EVENTS": self.out})
        self.assertIn("reply: p95=60 s (n=", r.stdout)
        r = run(MEASURE, "--clean", "replies", env={"STATE_DIR": os.path.dirname(self.out)})
        self.assertIn("clean in a row", r.stdout)  # no flag, no env: STATE default path

    def make_db(self, wrong_key=False):
        import sqlite3
        p = os.path.join(self.d, "secretary.db")
        c = sqlite3.connect(p)
        c.executescript("""
        CREATE TABLE items(id INTEGER PRIMARY KEY, issue INTEGER, created TEXT, repo TEXT,
          kind TEXT DEFAULT 'comment', closed_at TEXT);
        CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER,
          body TEXT, created TEXT, sent_at TEXT, repo TEXT);""")
        for n in range(1, 4):  # routed log keys c1.. are text; here plain ids 7, 8
            pass
        t = T0 + 100
        c.execute("INSERT INTO items VALUES(7,5,?,'r','comment',?)", (iso(t), iso(t + 70)))
        c.execute("INSERT INTO items VALUES(8,5,?,'r','comment',NULL)", (iso(t + 500),))
        c.execute("INSERT INTO items VALUES(9,0,?,NULL,'alert',NULL)", (iso(t),))  # system kind
        c.execute("INSERT INTO outbox VALUES(1,?,5,'ok',?,?,'r')",
                  (8 if wrong_key else 7, iso(t + 10), iso(t + 70)))
        c.execute("INSERT INTO outbox VALUES(2,NULL,5,'q <!-- ask: ok|problem -->',?,?,'r')",
                  (iso(t + 100), iso(t + 120)))
        c.execute("INSERT INTO outbox VALUES(3,NULL,6,'q <!-- ask: ok -->',?,?,'r')",
                  (iso(t + 100), iso(t + 130)))   # never answered
        c.execute("INSERT INTO outbox VALUES(4,NULL,5,'plain comment',?,?,'r')",
                  (iso(t), iso(t + 1)))           # not an ask
        c.execute("INSERT INTO outbox VALUES(5,9,5,'unsent',?,NULL,'r')", (iso(t),))
        c.commit()
        c.close()
        self.db = p
        return t

    def events(self):
        return [json.loads(l) for l in open(self.out)]

    def test_db_events_exact(self):
        t = self.make_db()
        open(self.l, "w").write("%s routed item 7 (comment) on #5 to w\n" % iso(t))
        self.j2 = self.j
        json.dump({"entries": []}, open(self.j, "w"))
        self.export()
        got = sorted((e["type"], e["at"], json.dumps(e["data"], sort_keys=True)) for e in self.events())
        self.assertEqual(got, sorted([
            ("msg_in", t, '{"key": "7"}'),  # routed log and items row: one line
            ("user_wait", t, '{"item": "i7"}'),
            ("user_done", t + 70, '{"item": "i7"}'),
            ("msg_in", t + 500, '{"key": "8"}'),
            ("user_wait", t + 500, '{"item": "i8"}'),
            ("reply_sent", t + 70, '{"key": "7"}'),
            ("ask_wait", t + 120, '{"item": "o2"}'),
            ("ask_done", t + 500, '{"item": "o2"}'),
            ("ask_wait", t + 130, '{"item": "o3"}'),
        ]))
        first = open(self.out).read()
        self.export()
        self.assertEqual(open(self.out).read(), first)

    def test_wrong_reply_key_is_caught(self):
        t = self.make_db(wrong_key=True)  # reply goes to item 8, not 7
        open(self.l, "w").write("%s routed item 7 (comment) on #5 to w\n" % iso(t))
        json.dump({"entries": []}, open(self.j, "w"))
        self.export()
        keys = {e["data"]["key"] for e in self.events() if e["type"] == "reply_sent"}
        self.assertNotEqual(keys, {"7"})

    def test_measure_gives_reply_p95_from_db(self):
        import sqlite3
        p = os.path.join(self.d, "s.db")
        c = sqlite3.connect(p)
        c.executescript("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, created TEXT,"
                        " closed_at TEXT);"
                        "CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER,"
                        " body TEXT, created TEXT, sent_at TEXT, repo TEXT);")
        log = []
        for n in range(1, 31):
            t = T0 + n * 600
            log.append("%s routed item %d (comment) on #5 to w" % (iso(t), n))
            c.execute("INSERT INTO outbox VALUES(?,?,5,'x',?,?,'r')", (n, n, iso(t), iso(t + 60)))
        c.commit()
        c.close()
        open(self.l, "w").write("\n".join(log) + "\n")
        json.dump({"entries": []}, open(self.j, "w"))
        self.db = p
        self.export()
        r = run(MEASURE, "--targets", "--now", str(T0 + DAY), env={"PHASE5_EVENTS": self.out})
        self.assertIn("reply: p95=60 s", r.stdout)
        self.assertNotIn("too few", r.stdout.split("reply:")[1].splitlines()[0])

    def test_reply_p95_from_items_without_routed_log(self):
        """#2254: most user items are never routed to a worker; msg_in must
        come from items, else reply has n=0 (live phase5-measure)."""
        import sqlite3
        p = os.path.join(self.d, "u.db")
        c = sqlite3.connect(p)
        c.executescript("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, issue INTEGER,"
                        " created TEXT, closed_at TEXT, repo TEXT);"
                        "CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER,"
                        " body TEXT, created TEXT, sent_at TEXT, repo TEXT);")
        for n in range(1, 26):
            t = T0 + n * 600
            c.execute("INSERT INTO items VALUES(?,?,5,?,?,'r')",
                      (n, x.USER_KINDS[n % len(x.USER_KINDS)], iso(t), iso(t + 60)))
            c.execute("INSERT INTO outbox VALUES(?,?,5,'x',?,?,'r')", (n, n, iso(t), iso(t + 60)))
        c.execute("INSERT INTO items VALUES(99,'alert',0,?,NULL,NULL)", (iso(T0),))  # not the user's
        c.execute("INSERT INTO outbox VALUES(99,NULL,5,'q <!-- ask: ok -->',?,?,'r')",
                  (iso(T0), iso(T0)))  # open ask: not a user item
        c.commit()
        c.close()
        open(self.l, "w").write("")  # no routed log at all
        json.dump({"entries": []}, open(self.j, "w"))
        self.db = p
        self.export()
        r = run(MEASURE, "--targets", "--now", str(T0 + DAY), env={"PHASE5_EVENTS": self.out})
        self.assertIn("reply: p95=60 s (n=25", r.stdout)
        self.assertIn("oldest user item: 60 s", r.stdout)

    def test_pr_repo_needs_user_tag(self):
        """#2254: worker PR reports are untagged owner comments on the PR
        repo; only "[user" bodies there are the user's (live DB, PR 1962)."""
        rows = [  # kind, repo, body, user's?
            ("comment", "o/pub", "worker report item 5430 Done: E2", False),
            ("issue", "o/pub", "no tag", False),
            ("edit", "o/pub", "x [user] later", False),
            ("comment", "o/pub", "[user] please fix", True),
            ("issue", "o/pub", "  [user via app] new", True),
            ("edit", "o/pub", "[user] edited", True),
            ("comment", "o/board", "no tag", True),
            ("issue", "o/board", "no tag", True),
            ("chat", "o/pub", "no tag", True),
            ("sketch", None, None, True),
            ("alert", "o/board", "[user] x", False),
        ]
        for kind, repo, body, want in rows:
            self.assertEqual(x.is_user_item(kind, repo, body, "o/pub"), want, (kind, repo, body))
        self.assertTrue(x.is_user_item("comment", "o/pub", "no tag", ""))  # no PUBLIC_REPO

    def test_pr_repo_rule_in_db_export(self):
        import sqlite3
        p = os.path.join(self.d, "t.db")
        c = sqlite3.connect(p)
        c.executescript("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, issue INTEGER,"
                        " body TEXT, created TEXT, closed_at TEXT, repo TEXT);"
                        "CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER,"
                        " body TEXT, created TEXT, sent_at TEXT, repo TEXT);")
        c.execute("INSERT INTO items VALUES(1,'comment',5,'worker report',?,NULL,'o/pub')", (iso(T0),))
        c.execute("INSERT INTO items VALUES(2,'comment',5,'[user] hi',?,NULL,'o/pub')", (iso(T0),))
        c.execute("INSERT INTO items VALUES(3,'comment',5,'hi',?,NULL,'o/board')", (iso(T0),))
        c.commit()
        c.close()
        env = dict(PUBLIC_REPO="o/pub", BOARD_CONFIG=os.path.join(self.d, "none.env"))
        old = {k: os.environ.get(k) for k in env}
        os.environ.update(env)
        try:
            ev = x.from_secretary_db(p)
        finally:
            for k, v in old.items():
                os.environ.pop(k, None) if v is None else os.environ.__setitem__(k, v)
        waits = sorted(e["data"]["item"] for e in ev if e["type"] == "user_wait")
        self.assertEqual(waits, ["i2", "i3"])

    def test_user_kinds_table(self):
        self.assertEqual(set(x.USER_KINDS), {"issue", "comment", "edit", "chat", "sketch"})

    def test_measure_without_file_says_how(self):
        r = run(MEASURE, "--clean", "replies", env={"STATE_DIR": self.d + "/none", "PHASE5_EVENTS": ""})
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("phase5-export-events", r.stderr)


class AskOnePassTest(unittest.TestCase):
    """#3039: asks are matched to items in one read, same as the old query."""

    def setUp(self):
        import random
        import sqlite3
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d)
        self.db = os.path.join(self.d, "secretary.db")
        c = sqlite3.connect(self.db)
        c.executescript("""
        CREATE TABLE items(id INTEGER PRIMARY KEY, issue INTEGER, created TEXT, repo TEXT,
          kind TEXT DEFAULT 'comment', closed_at TEXT);
        CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER,
          body TEXT, created TEXT, sent_at TEXT, repo TEXT);""")
        rnd = random.Random(3039)
        repos = ["a", "b", None, ""]
        for i in range(1, 400):  # items over 6 issues, 4 repos (NULL and '' match)
            c.execute("INSERT INTO items VALUES(?,?,?,?,'alert',NULL)",
                      (i, rnd.choice([1, 2, 3, 4, 5, None]),
                       iso(T0 + rnd.randrange(0, 2000)), rnd.choice(repos)))
        for o in range(1, 300):  # asks, some at the same second as an item
            c.execute("INSERT INTO outbox VALUES(?,NULL,?,'q <!-- ask: ok -->',?,?,?)",
                      (o, rnd.choice([1, 2, 3, 4, 6, None]),
                       iso(T0 + rnd.randrange(0, 2000)), iso(T0 + 2000), rnd.choice(repos)))
        c.commit()
        c.close()

    def old_ask_done(self):
        """Reference: the per-ask query before #3039."""
        import sqlite3
        c = sqlite3.connect(self.db)
        out = []
        for oid, issue, created, repo in c.execute(
                "SELECT id, issue, created, repo FROM outbox ORDER BY id").fetchall():
            r = c.execute("SELECT MIN(created) FROM items WHERE issue=? AND created>?"
                          " AND COALESCE(repo,'')=COALESCE(?,'')",
                          (issue, created, repo)).fetchone()
            if r and r[0]:
                out.append({"type": "ask_done", "at": max(x._iso(r[0]), T0 + 2000),
                            "data": {"item": "o%d" % oid}})
        c.close()
        return out

    def test_same_events_as_old_query(self):
        got = [e for e in x.from_secretary_db(self.db) if e["type"] == "ask_done"]
        want = self.old_ask_done()
        self.assertGreater(len(want), 50)
        self.assertLess(len(want), 299)  # some asks have no later item
        self.assertEqual(got, want)

    def test_fixed_number_of_selects(self):
        import sqlite3
        real = sqlite3.connect
        seen = []

        def spy(*a, **k):
            c = real(*a, **k)
            c.set_trace_callback(seen.append)
            return c
        sqlite3.connect = spy
        try:
            x.from_secretary_db(self.db)
        finally:
            sqlite3.connect = real
        sel = [s for s in seen if s.lstrip().upper().startswith("SELECT")]
        self.assertLessEqual(len(sel), 3, sel[:5])


class HubMapTest(unittest.TestCase):
    """Cutover flips and hub events become measure types (#3034)."""

    def flip(self, to="new", at=T0):
        return {"id": "j9", "task": "cutover:builds", "type": "cutover", "agent": "t", "at": at + 5,
                "body": {"pair": "builds", "from": "old", "to": to, "at": at}}

    def hub(self, n):
        """n task.created rows, ids 1..n."""
        return [{"id": i, "type": "task.created", "at": T0 + i, "agent": "a", "data": {"task_id": "t-%d" % i}}
                for i in range(1, n + 1)]

    def test_flip_to_new_gives_clean_window(self):
        d = tempfile.mkdtemp()
        out = os.path.join(d, "e.jsonl")
        # 3 slots busy for the hour a task waits ready: since #3308 a day
        # with no busy sample is dirty
        busy = [{"id": 1, "type": "task.created", "at": T0 + 1, "agent": "a", "data": {"task_id": "t-1"}}]
        for i in (1, 2, 3):
            lease = {"task_id": "x-%d" % i, "lease_id": "l-%d" % i}
            busy += [{"id": 1 + i, "type": "task.claimed", "at": T0 + 1, "agent": "w%d" % i, "data": lease},
                     {"id": 4 + i, "type": "task.completed", "at": T0 + 3600, "agent": "w%d" % i, "data": lease}]
        busy.append({"id": 8, "type": "task.claimed", "at": T0 + 3600, "agent": "w1",
                     "data": {"task_id": "t-1", "lease_id": "l-9"}})
        x.export(out, [self.flip()], [], hub_events=busy)
        r = run(MEASURE, "--clean", "builds", "--events", out, "--now", str(T0 + DAY + 10))
        self.assertIn("day 1 (start %d): clean" % T0, r.stdout)
        self.assertIn("1 clean in a row", r.stdout)
        shutil.rmtree(d)

    def test_hub_types_once_over_two_pages(self):
        evs = self.hub(130) + [
            {"id": 131, "type": "task.claimed", "at": T0 + 200, "agent": "w1", "data": {"task_id": "t-1", "lease_id": "l-1"}},
            {"id": 132, "type": "task.completed", "at": T0 + 300, "agent": "w1", "data": {"task_id": "t-1", "lease_id": "l-1"}},
            {"id": 133, "type": "case.opened", "at": T0 + 301, "agent": "w1", "data": {"case_id": "c-1"}},
            {"id": 134, "type": "case.closed", "at": T0 + 302, "agent": "w1", "data": {"case_id": "c-1"}},
            {"id": 135, "type": "lease.expired", "at": T0 + 303, "agent": "hub", "data": {"task_id": "t-9", "lease_id": "l-9"}},
        ]
        calls = []

        def get(path):
            calls.append(path)
            after = int(path.split("after=")[1].split("&")[0])
            lim = int(path.split("limit=")[1])
            return 200, {"events": [e for e in evs if e["id"] > after][:lim], "last_id": 135}
        got, last = x.fetch_hub_events(get, limit=100)
        self.assertEqual((len(got), last), (135, 135))
        self.assertEqual(len(calls), 2)
        out = x.from_hub_events(got)
        by = {}
        for e in out:
            by[e["type"]] = by.get(e["type"], 0) + 1
        self.assertEqual(by, {"task_ready": 130, "task_started": 1, "lease_start": 1, "lease_end": 1,
                              "pain_open": 1, "pain_close": 1})
        self.assertEqual([e["data"] for e in out if e["type"] == "lease_end"], [{"slot": "w1"}])

    def test_pain_open_owner_from_cases(self):
        """#3303: the case list gives pain_open its owner (own field, else
        the catalog's owner for the kind); a case not listed gets none."""
        rows = [{"id": i, "type": "case.opened", "at": T0 + i, "agent": "w1", "data": {"case_id": c}}
                for i, c in enumerate(("c-1", "c-2", "c-3"), 1)]
        cases = [{"id": "c-1", "kind": "ci_failing", "owner": "secretary"},
                 {"id": "c-2", "kind": "unchecked_push", "owner": None}]
        got = [e["data"] for e in x.from_hub_events(rows, cases)]
        self.assertEqual(got, [{"case": "c-1", "owner": "secretary"}, {"case": "c-2", "owner": "merger"},
                               {"case": "c-3"}])

    def test_measure_dirty_only_for_pair_owner(self):
        """#3303 done-when: a case open 61 min owned by a pair role makes
        that day dirty in phase5-measure --clean; another role's case not."""
        import gen_seed as g
        base, now = g.three_days()
        opened = T0 + DAY + 100  # day 2, closed 61 min later
        rows = [{"id": 1, "type": "case.opened", "at": opened, "agent": "w1", "data": {"case_id": "c-9"}},
                {"id": 2, "type": "case.closed", "at": opened + 61 * 60, "agent": "w1", "data": {"case_id": "c-9"}}]
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        for owner, dirty in (("secretary", True), ("reporter", True), ("tests", False)):
            ev = base + x.from_hub_events(rows, [{"id": "c-9", "kind": "x", "owner": owner}])
            p = os.path.join(d, "ev.jsonl")
            g.write(p, ev)
            r = run(MEASURE, "--clean", "replies", "--events", p, "--now", str(now))
            line = "day 2 (start %d): dirty - pain case c-9 open over 60 min" % (T0 + DAY)
            self.assertEqual(line in r.stdout, dirty, owner + ": " + r.stdout)
            self.assertEqual(r.returncode, 1 if dirty else 0, r.stdout)

    def test_second_export_adds_no_line(self):
        d = tempfile.mkdtemp()
        out = os.path.join(d, "e.jsonl")
        n = x.export(out, [self.flip()], [], hub_events=self.hub(5))
        self.assertEqual(n, 6)
        self.assertEqual(x.export(out, [self.flip()], [], hub_events=self.hub(5)), 6)
        shutil.rmtree(d)

    def test_break_glass_journal_entry_makes_day_dirty(self):
        """cutover.guard journals break_glass; the day it falls in is dirty (#3314)."""
        bg = {"id": "j10", "task": "cutover:builds", "type": "break_glass", "agent": "t", "at": T0 + 99,
              "body": {"pair": "builds", "who": "w", "what": "x", "at": T0 + 50}}
        self.assertEqual(x.from_journal([bg]), [{"type": "break_glass", "at": T0 + 50, "data": {"pair": "builds"}}])
        d = tempfile.mkdtemp()
        out = os.path.join(d, "e.jsonl")
        x.export(out, [self.flip(), bg], [])
        r = run(MEASURE, "--clean", "builds", "--events", out, "--now", str(T0 + DAY + 10))
        self.assertIn("break-glass use", r.stdout)
        self.assertNotIn("day 1 (start %d): clean" % T0, r.stdout)
        shutil.rmtree(d)

    def test_unsourced_list_matches_mapping_and_readme(self):
        import re
        import metrics
        mapped = {e["type"] for e in x.from_hub_events(self.hub(1) + [
            {"id": 2, "type": "task.claimed", "at": 1, "agent": "a", "data": {"task_id": "t", "lease_id": "l"}},
            {"id": 3, "type": "task.completed", "at": 2, "agent": "a", "data": {"task_id": "t", "lease_id": "l"}},
            {"id": 4, "type": "case.opened", "at": 3, "agent": "a", "data": {"case_id": "c"}},
            {"id": 5, "type": "case.closed", "at": 4, "agent": "a", "data": {"case_id": "c"}}])}
        self.assertEqual(mapped, set(x.HUB_MAPPED))
        own = {"msg_in", "reply_sent", "user_wait", "user_done", "ask_wait", "ask_done", "switch_flip",
               "break_glass"}
        doc = metrics.__doc__.split("Event types read")[1]
        types = set(re.findall(r"([a-z]+_[a-z]+)[{ ,]", doc))
        self.assertEqual(types - own - set(x.HUB_MAPPED), set(x.UNSOURCED) - {"merged"})
        readme = open(os.path.join(ROOT, "modules", "phase5", "README.md")).read()
        listed = re.search(r"Measure types without a source: (.*)\.", readme).group(1)
        self.assertEqual(set(re.findall(r"`(\w+)`", listed)), set(x.UNSOURCED))


class RenameOldAsks(unittest.TestCase):
    """#3161: old o/p user lines become ask lines; i lines stay."""

    def run_export(self, old):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "e.jsonl")
        with open(out, "w") as f:
            f.write("".join(json.dumps(e) + "\n" for e in old))
        x.export(out, [], [], db_path=os.path.join(d, "none.db"))
        return [json.loads(l) for l in open(out)]

    def test_o_p_renamed_i_kept(self):
        got = self.run_export([
            {"type": "user_wait", "at": 10, "data": {"item": "o5"}},
            {"type": "user_done", "at": 20, "data": {"item": "p7"}},
            {"type": "user_wait", "at": 30, "data": {"item": "i3"}}])
        self.assertEqual([(e["type"], e["at"], e["data"]["item"]) for e in got],
                         [("ask_wait", 10, "o5"), ("ask_done", 20, "p7"),
                          ("user_wait", 30, "i3")])

    def test_renamed_old_and_new_ask_give_one_line(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d)
        out = os.path.join(d, "e.jsonl")
        with open(out, "w") as f:
            f.write(json.dumps({"type": "user_wait", "at": 10, "data": {"item": "o5"}}) + "\n")
        new = [{"task": x.JOURNAL_TASK, "type": "ask_wait", "at": 10, "body": {"item": "o5"}}]
        self.assertEqual(x.export(out, new, [], db_path=os.path.join(d, "none.db")), 1)
        self.assertEqual(json.loads(open(out).read())["type"], "ask_wait")


class HubCursorTest(unittest.TestCase):
    """#3312 (part of #1728): read only new hub events, 1000 a page,
    keep the mapped rows; OUT.cursor holds the last id and open leases."""

    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.out = os.path.join(self.d, "e.jsonl")
        self.evs, self.calls, self.hub_last = [], [], None

    def tearDown(self):
        os.chmod(self.d, 0o700)
        shutil.rmtree(self.d)

    def get(self, path):
        """Hub-shaped GET /events: counts requests, pages by after/limit."""
        self.calls.append(path)
        q = dict(kv.split("=") for kv in path.split("?")[1].split("&"))
        last = self.hub_last if self.hub_last is not None else (self.evs[-1]["id"] if self.evs else 0)
        lim = min(int(q["limit"]), 1000)
        after = int(q.get("after", 0))
        page = [] if lim == 0 else [e for e in self.evs if e["id"] > after][:lim]
        return 200, {"events": page, "last_id": last}

    def add(self, typ, agent="w1", **data):
        i = len(self.evs) + 1
        self.evs.append({"id": i, "type": typ, "at": T0 + i, "agent": agent, "data": data})

    def lines(self):
        return open(self.out).read().splitlines()

    def test_page_constant_is_hub_max(self):
        src = open(os.path.join(ROOT, "modules", "hub", "routes.py")).read()
        self.assertIn("EVENTS_MAX = %d " % x.EVENTS_PAGE, src)

    def test_first_fetch_three_pages_no_heartbeat(self):
        for i in range(2500):
            if i % 25 == 0:
                self.add("task.created", task_id="t-%d" % i)
            else:
                self.add("lease.heartbeat", lease_id="l-1")
        rows, last = x.fetch_hub_events(self.get)
        self.assertEqual(len(self.calls), 3)
        self.assertTrue(all("limit=1000" in c for c in self.calls), self.calls)
        self.assertEqual((len(rows), last), (100, 2500))
        self.assertNotIn("lease.heartbeat", {r["type"] for r in rows})

    def test_second_run_asks_after_cursor_and_adds_nothing(self):
        self.add("task.created", task_id="t-1")
        self.add("lease.heartbeat")
        x.export_from_hub(self.out, self.get, [], [])
        self.assertEqual(x.read_cursor(self.out), (2, {}))
        before, self.calls = self.lines(), []
        x.export_from_hub(self.out, self.get, [], [])
        self.assertEqual(self.calls, ["/events?limit=0", "/events?after=2&limit=1000"])
        self.assertEqual(self.lines(), before)

    def test_lease_across_runs_gets_slot(self):
        self.add("task.claimed", agent="w2", task_id="t-1", lease_id="l-1")
        x.export_from_hub(self.out, self.get, [], [])
        self.assertEqual(x.read_cursor(self.out), (1, {"l-1": "w2"}))
        self.add("lease.released", agent="w2", task_id="t-1", lease_id="l-1")
        x.export_from_hub(self.out, self.get, [], [])
        ends = [json.loads(l) for l in self.lines() if '"lease_end"' in l]
        self.assertEqual([e["data"] for e in ends], [{"slot": "w2"}])
        self.assertEqual(x.read_cursor(self.out), (2, {}))

    def test_failed_export_keeps_old_cursor(self):
        self.add("task.created", task_id="t-1")
        x.export_from_hub(self.out, self.get, [], [])
        old = open(x.cursor_path(self.out)).read()
        self.add("task.created", task_id="t-2")
        os.chmod(self.d, 0o500)
        if os.access(self.d, os.W_OK):
            self.skipTest("root ignores folder modes")
        with self.assertRaises(OSError):
            x.export_from_hub(self.out, self.get, [], [])
        self.assertEqual(open(x.cursor_path(self.out)).read(), old)

    def test_reset_hub_starts_at_zero_no_duplicate(self):
        self.add("task.created", task_id="t-1")
        self.add("task.created", task_id="t-2")
        x.export_from_hub(self.out, self.get, [], [])
        self.evs = self.evs[:1]  # store reset: last_id 1 < cursor 2
        self.calls = []
        x.export_from_hub(self.out, self.get, [], [])
        self.assertEqual(self.calls[1], "/events?after=0&limit=1000")
        self.assertEqual(len(self.lines()), len(set(self.lines())))
        self.assertEqual(len(self.lines()), 2)
        self.assertEqual(x.read_cursor(self.out)[0], 1)

    def test_pass_budget_stops_paging_then_resumes(self):
        import contextlib
        import io
        import time
        for i in range(6000):
            self.add("task.created", task_id="t-%d" % i)
        real = self.get

        def slow(path):
            if "limit=0" not in path:
                time.sleep(1)
            return real(path)
        old = os.environ.get("EXPORT_PASS_MAX_S")
        os.environ["EXPORT_PASS_MAX_S"] = "2"
        err = io.StringIO()
        t = time.monotonic()
        try:
            with contextlib.redirect_stderr(err):
                x.export_from_hub(self.out, slow, [], [])
        finally:
            if old is None:
                del os.environ["EXPORT_PASS_MAX_S"]
            else:
                os.environ["EXPORT_PASS_MAX_S"] = old
        self.assertLess(time.monotonic() - t, 4)
        self.assertIn("EXPORT_PASS_MAX_S", err.getvalue())
        self.assertEqual(len(self.lines()), 2000)
        self.assertEqual(x.read_cursor(self.out)[0], 2000)
        x.export_from_hub(self.out, self.get, [], [])
        self.assertEqual(len(self.lines()), 6000)
        self.assertEqual(len(set(self.lines())), 6000)
        self.assertEqual(x.read_cursor(self.out)[0], 6000)

    def test_default_budget_at_most_100(self):
        os.environ.pop("EXPORT_PASS_MAX_S", None)
        self.assertLessEqual(x.pass_budget(), 100)

    def test_bad_cursor_starts_at_zero(self):
        open(x.cursor_path(self.out), "w").write("{not json")
        self.assertEqual(x.read_cursor(self.out), (0, {}))


if __name__ == "__main__":
    unittest.main()
