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


if __name__ == "__main__":
    unittest.main()
