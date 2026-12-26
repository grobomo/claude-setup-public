"""Tests for modules/phase5/replies_new_tick.py (card MQ, #3302, part of #1728).
Run: python3 -I tests/phase5/test_replies_new_tick.py
Env REPLIES_NEW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import atexit
import importlib.util
import os
import shutil
import sqlite3
import subprocess
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("REPLIES_NEW_TICK_PATH",
                   os.path.join(ROOT, "modules", "phase5", "replies_new_tick.py"))
spec = importlib.util.spec_from_file_location("replies_new_tick", P)
rt = importlib.util.module_from_spec(spec)
# a mutant copy lives elsewhere: its sibling modules come from the repo
rt.__dict__["__file__"] = os.path.join(ROOT, "modules", "phase5", "replies_new_tick.py")
spec.loader.exec_module(rt)

NOW = 1800000000


def iso(t):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))


class FakeHub:
    """Replays by Idempotency-Key; lists tasks and deadlines."""
    def __init__(self):
        self.tasks, self.keys, self.deadlines, self.calls = [], {}, [], []
        self.cases = []

    def get(self, path):
        self.calls.append(("GET", path))
        if path == "/deadlines":
            return 200, {"deadlines": self.deadlines}
        if path == "/cases":
            return 200, {"cases": self.cases}
        if path.startswith("/tasks/"):
            t = [t for t in self.tasks if path == "/tasks/" + t["id"]]
            return (200, t[0]) if t else (404, {})
        if path.startswith("/tasks"):
            return 200, {"tasks": [t for t in self.tasks if t["state"] == "ready"]}
        return 404, {}

    def post(self, path, body, key=None):
        self.calls.append(("POST", path))
        if key in self.keys:
            return 200, self.keys[key]
        if path == "/tasks":
            r = dict(body, id="t%d" % (len(self.tasks) + 1), state="ready")
            self.tasks.append(r)
        elif path == "/deadlines":
            r = dict(body, id="d%d" % (len(self.deadlines) + 1), state="pending")
            self.deadlines.append(r)
        elif path.startswith("/cases/"):
            for c in self.cases:
                if path == "/cases/%s/close" % c["id"]:
                    c["state"] = "closed"
            return 200, {}
        elif path.endswith("/hold"):
            for t in self.tasks:
                if path == "/tasks/%s/hold" % t["id"]:
                    t["hold"] = body["hold"]
            return 200, {}
        else:
            r = dict(body)
        self.keys[key] = r
        return 201, r

    def end(self):  # deadline ended by the tick
        return [d for d in self.deadlines if d["state"] != "pending"]


_ROOT = tempfile.mkdtemp()
atexit.register(shutil.rmtree, _ROOT, True)


def make_db(rows):
    f = tempfile.NamedTemporaryFile(suffix=".db", delete=False, dir=_ROOT)
    f.close()
    c = sqlite3.connect(f.name)
    c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, issue INTEGER,"
              " title TEXT, body TEXT, created TEXT, status TEXT DEFAULT 'waiting',"
              " note TEXT, repo TEXT, due TEXT)")
    for r in rows:
        c.execute("INSERT INTO items(id,kind,issue,created,status,repo,due,note)"
                  " VALUES(?,?,?,?,?,?,?,?)",
                  (r["id"], r["kind"], r.get("issue", 5), iso(NOW - r.get("age", 60)),
                   r.get("status", "waiting"), "o/r", r.get("due"), r.get("note")))
    c.commit()
    c.close()
    return f.name


def state(word):
    d = tempfile.mkdtemp(dir=_ROOT)
    os.makedirs(os.path.join(d, "cutover"))
    with open(os.path.join(d, "cutover", "replies"), "w") as f:
        f.write(word + "\n")
    return d


class Tick(unittest.TestCase):
    def test_not_new_makes_no_hub_call(self):
        db = make_db([{"id": 1, "kind": "comment"}])
        for w in ("old", "shadow"):
            hub = FakeHub()
            self.assertEqual(rt.tick(hub, db, NOW, state(w)), (0, 0, 0, 0))
            self.assertEqual(hub.calls, [])

    def test_comment_gets_one_task_and_replay_none(self):
        db = make_db([{"id": 7, "kind": "comment"}])
        hub, s = FakeHub(), state("new")
        self.assertEqual(rt.tick(hub, db, NOW, s).tasks, 1)
        rt.tick(hub, db, NOW + 300, s)
        self.assertEqual([t["title"] for t in hub.tasks if t["title"].startswith("reply")], ["reply to item 7"])
        self.assertIn("reply-7", hub.keys)

    def test_kinds_and_due(self):
        db = make_db([
            {"id": 1, "kind": "chat"}, {"id": 2, "kind": "p0"},
            {"id": 3, "kind": "reminder", "due": iso(NOW + 3600)},
            {"id": 4, "kind": "comment", "due": iso(NOW + 3600)},
            {"id": 5, "kind": "issue", "age": 2 * 86400},
            {"id": 6, "kind": "comment", "due": iso(NOW)},
            {"id": 8, "kind": "comment", "status": "done"}])
        hub = FakeHub()
        rt.tick(hub, db, NOW, state("new"))
        self.assertEqual(sorted(t["payload"]["item"] for t in hub.tasks if "item" in t["payload"]), ["5", "6"])

    def test_new_makes_report_tasks_shadow_none(self):
        db = make_db([])
        # 2026-12-28 14:10 UTC = 08:10 CST Monday: major-digest, weekly note, qa-notes
        now = 1798467000
        hub = FakeHub()
        c = rt.tick(hub, db, now, state("new"))
        self.assertEqual(c.reports, 3)
        self.assertEqual(sorted(t["title"] for t in hub.tasks),
                         ["report major-digest", "report qa-notes", "report weekly-process-note"])
        hub = FakeHub()
        rt.tick(hub, db, now, state("shadow"))
        self.assertEqual(hub.tasks, [])

    def test_retired_acts_as_new(self):
        db = make_db([{"id": 1, "kind": "comment"}])
        hub = FakeHub()
        self.assertEqual(rt.tick(hub, db, NOW, state("retired")).tasks, 1)

    def test_done_item_task_held_deadline_ended(self):
        db = make_db([{"id": 9, "kind": "comment", "status": "done"}])
        hub = FakeHub()
        rl = rt.live
        rl.reply_task(hub, {"id": 9, "repo": "o/r", "number": 5}, NOW)
        c = rt.tick(hub, db, NOW + 60, state("new"))
        self.assertEqual((c.tasks, c.ended, c.held), (0, 1, 1))
        self.assertTrue(hub.tasks[0].get("hold"))
        self.assertEqual(len(hub.deadlines), 1)

    def test_late_case_of_done_item_closed(self):
        db = make_db([{"id": 9, "kind": "comment", "status": "done"}])
        hub = FakeHub()
        t = rt.live.reply_task(hub, {"id": 9, "repo": "o/r", "number": 5}, NOW)
        hub.cases.append({"id": "c1", "kind": "deadline-late", "task_id": t["id"]})
        rt.tick(hub, db, NOW + 60, state("new"))
        self.assertEqual(hub.cases[0]["state"], "closed")

    @staticmethod
    def slurp(p):
        with open(p, "rb") as f:
            return f.read()

    def test_db_read_only(self):
        db = make_db([{"id": 1, "kind": "comment"}])
        before = self.slurp(db)
        rt.tick(FakeHub(), db, NOW, state("new"))
        self.assertEqual(self.slurp(db), before)


class Wrapper(unittest.TestCase):
    def test_shadow_exits_0_without_socket(self):
        s = state("shadow")
        env = {k: v for k, v in os.environ.items() if k != "HUB_SOCKET"}
        env.update(STATE=s, CUTOVER_STATE=s)
        r = subprocess.run([os.path.join(ROOT, "tools", "run-phase5-replies-new-tick")],
                           env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual((r.returncode, r.stdout), (0, ""), r.stderr)


if __name__ == "__main__":
    unittest.main()
