"""Shadow tick ends the reply deadline of a handled item (#2683).
Run: python3 -I tests/phase5/test_shadow_reply_deadline.py
Env SHADOW_TICK_PATH / REPLIES_LIVE_PATH point at mutant copies (tools/run-mutation)."""
import importlib.util
import os
import shutil
import sqlite3
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import tick  # noqa: E402


def load(name, env, rel):
    p = os.environ.get(env, os.path.join(ROOT, *rel))
    spec = importlib.util.spec_from_file_location(name, p)
    m = importlib.util.module_from_spec(spec)
    m.__dict__["__file__"] = os.path.join(ROOT, *rel)
    spec.loader.exec_module(m)
    return m


st = load("shadow_tick", "SHADOW_TICK_PATH", ("modules", "phase5", "shadow_tick.py"))
NOW = int(time.time())
LATE = NOW + 3 * 3600  # well past every reply deadline


class Hub:
    """Small stateful hub: tasks, deadlines, cases, idempotency keys."""
    def __init__(self):
        self.keys, self.tasks, self.dls, self.cases, self.clock = {}, {}, {}, {}, NOW

    def _once(self, key, fn):
        if key not in self.keys:
            self.keys[key] = fn()
        return self.keys[key]

    def post(self, path, body, key=None):
        if path == "/tasks":
            def f():
                t = {"id": "t%d" % (len(self.tasks) + 1), "payload": body.get("payload")}
                self.tasks[t["id"]] = t
                return 201, t
            return self._once(key, f)
        if path == "/deadlines":
            def f():
                d = {"id": "d%d" % (len(self.dls) + 1), "state": "pending", "due_at": body["due_at"],
                     "task_id": body.get("task_id"), "note": body.get("note")}
                self.dls[d["id"]] = d
                return 201, d
            return self._once(key, f)
        if path.endswith("/fire"):
            d = self.dls[path.split("/")[2]]
            if d["state"] == "fired":
                return 409, {}
            d["state"] = "fired"
            return 200, d
        if path.endswith("/close"):
            self.cases[path.split("/")[2]]["state"] = "closed"
            return 200, {}
        if path == "/journal":
            return 201, {}
        if path.startswith("/tasks/") and path.endswith("/hold"):
            self.tasks[path.split("/")[2]]["hold"] = body["hold"]
            return 200, {}
        raise AssertionError(path)

    def get(self, path):
        if path == "/tasks?state=ready":
            return 200, {"tasks": list(self.tasks.values())}
        if path.startswith("/tasks/"):
            t = self.tasks.get(path.split("/")[2])
            return (200, t) if t else (404, {})
        if path == "/deadlines":
            return 200, {"deadlines": list(self.dls.values())}
        assert path == "/cases"
        return 200, {"cases": list(self.cases.values())}

    def call(self, method, path, body=None, key=None):  # the clock's view
        if path == "/time":
            return {"now": self.clock}
        if path == "/deadlines":
            return {"deadlines": list(self.dls.values())}
        if path.startswith("/events"):
            return {"events": [{"type": "deadline.created", "at": NOW, "data": {"deadline_id": i}}
                               for i in self.dls]}
        if path == "/pain":
            def f():
                c = {"id": "c%d" % (len(self.cases) + 1), "kind": body["kind"], "state": "open",
                     "task_id": body.get("task_id")}
                self.cases[c["id"]] = c
                return c
            self._once(key, f)
        return {}

    def late_cases(self):
        return [c for c in self.cases.values() if c["kind"] == "deadline-late" and c["state"] != "closed"]


class Case(unittest.TestCase):
    def setUp(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        self.state = os.path.join(d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        with open(os.path.join(self.state, "cutover", "replies"), "w") as f:
            f.write("shadow\n")
        self.db, self.box = os.path.join(d, "s.db"), os.path.join(d, "box")
        c = sqlite3.connect(self.db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT, issue INTEGER,"
                  " title TEXT, body TEXT, created TEXT, status TEXT, note TEXT, repo TEXT, closed_at TEXT)")
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 40 * 60))
        c.execute("INSERT INTO items VALUES(1,'k','comment',5,'t','hi',?,'done','a reply','o/r',NULL)", (ts,))
        c.execute("INSERT INTO items VALUES(2,'k','comment',5,'t','hi',?,'new',NULL,'o/r',NULL)", (ts,))
        c.commit()
        c.close()
        cmd = os.path.join(d, "draft")
        with open(cmd, "w") as f:
            f.write("#!/bin/sh\nexit 1\n")  # no draft ever: item 2 stays unhandled
        os.chmod(cmd, 0o755)
        os.environ["PHASE5_DRAFT_CMD"] = cmd
        os.environ["REPLIES_SHADOW_CHECK"] = "true"
        st.limiter.read_mem_kb = lambda *a: 8000 * 1024
        self.hub = Hub()

    def shadow(self):
        st.tick(self.hub, self.db, self.box, NOW, self.state)

    def clock(self, at=LATE):
        self.hub.clock = at
        tick.tick(self.hub)

    def pain_tasks(self):
        return sorted(c["task_id"] for c in self.hub.late_cases())

    def test_handled_no_pain_unhandled_pain(self):
        self.shadow()
        self.clock()
        self.assertEqual(self.pain_tasks(), ["t2"])  # item 2 only

    def test_handled_deadline_is_fired(self):
        self.shadow()
        self.assertEqual(sorted(d["state"] for d in self.hub.dls.values()), ["fired", "pending"])

    def test_existing_case_of_handled_item_closed(self):
        # earlier ticks left deadlines pending and the clock raised both cases
        st_old = st.live
        for cid in ("1", "2"):
            t = st_old.reply_task(self.hub, {"id": int(cid), "repo": "o/r", "number": 5}, NOW)
            self.hub.call("POST", "/pain", {"kind": "deadline-late", "task_id": t["id"]}, key="p" + cid)
        self.assertEqual(len(self.hub.late_cases()), 2)
        self.shadow()
        self.assertEqual(len(self.hub.late_cases()), 1)
        self.assertEqual(self.hub.late_cases()[0]["task_id"], self.hub.keys["reply-2"][1]["id"])

    def test_replay_is_quiet(self):
        self.shadow()
        self.shadow()
        self.clock()
        self.assertEqual(self.pain_tasks(), ["t2"])

    # #2688: merged items and old cases
    def add(self, i, age, status, note):
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - age))
        c = sqlite3.connect(self.db)
        c.execute("INSERT INTO items VALUES(?,'k','comment',5,'t','hi',?,?,?,'o/r',NULL)", (i, ts, status, note))
        c.commit()
        c.close()

    def old_case(self, i):
        t = st.live.reply_task(self.hub, {"id": i, "repo": "o/r", "number": 5}, NOW)
        self.hub.call("POST", "/pain", {"kind": "deadline-late", "task_id": t["id"]}, key="p%d" % i)
        return t["id"]

    def test_merged_item_no_pain(self):
        self.add(3, 40 * 60, "done", "merged into 1")
        self.shadow()
        self.clock()
        tid = self.hub.keys["reply-3"][1]["id"]
        self.assertNotIn(tid, self.pain_tasks())
        self.assertEqual(self.pain_tasks(), [self.hub.keys["reply-2"][1]["id"]])

    def test_old_done_case_closed_old_open_kept(self):
        far = st.WINDOW + 24 * 3600
        self.add(4, far, "done", "a reply")
        self.add(5, far, "deferred", None)
        self.add(6, far, "new", None)
        t4, t5, t6 = self.old_case(4), self.old_case(5), self.old_case(6)
        self.shadow()
        open_ = {c["task_id"] for c in self.hub.late_cases()}
        self.assertNotIn(t4, open_)
        self.assertNotIn(t5, open_)
        self.assertIn(t6, open_)  # still open in the secretary: keeps its case

    def test_case_of_unknown_task_kept(self):
        self.hub.call("POST", "/pain", {"kind": "deadline-late", "task_id": "zz"}, key="pz")
        self.shadow()
        self.assertIn("zz", {c["task_id"] for c in self.hub.late_cases()})

    # #2721: deadlines of items older than WINDOW
    def old_dl(self, i):
        d = {"id": "o%d" % i, "state": "pending", "due_at": NOW, "task_id": None,
             "note": "reply to item %d" % i}
        self.hub.dls[d["id"]] = d
        self.hub.keys["reply-dl-%d" % i] = (201, d)  # same key the ender posts
        return d

    def test_old_done_deadline_fired_open_kept(self):
        far = st.WINDOW + 24 * 3600
        self.add(7, far, "done", "a reply")
        self.add(8, far, "new", None)
        d7, d8 = self.old_dl(7), self.old_dl(8)
        d9 = self.old_dl(99)  # item missing from the DB
        self.shadow()
        self.assertEqual(d7["state"], "fired")
        self.assertEqual(d8["state"], "pending")
        self.assertEqual(d9["state"], "pending")

    def test_old_deadlines_capped_per_tick(self):
        far = st.WINDOW + 24 * 3600
        ds = []
        for i in range(100, 160):
            self.add(i, far, "done", "a reply")
            ds.append(self.old_dl(i))
        pend = lambda: sum(d["state"] == "pending" for d in ds)
        self.shadow()
        self.assertEqual(pend(), 10)
        self.shadow()
        self.assertEqual(pend(), 0)

    # #3283: hold ready reply tasks of done or deferred items
    def rtask(self, i, role="secretary", hold=None):
        t = {"id": "r%d" % i, "payload": {"item": i, "role": role}}
        if hold:
            t["hold"] = hold
        self.hub.tasks[t["id"]] = t
        return t

    def test_done_and_deferred_reply_tasks_held(self):
        self.add(20, 3600, "done", "a reply")
        self.add(21, 3600, "deferred", None)
        self.add(22, 3600, "waiting", None)
        self.add(23, 3600, "done", "a reply")
        a, b, c = self.rtask(20), self.rtask(21), self.rtask(22)
        d = self.rtask(23, hold="imported")
        e = {"id": "b20", "payload": {"item": 20, "role": "builder"}}
        self.hub.tasks["b20"] = e
        self.shadow()
        self.assertTrue(a["hold"] and b["hold"])
        self.assertNotIn("hold", c)
        self.assertEqual(d["hold"], "imported")
        self.assertNotIn("hold", e)

    def test_holds_capped_per_tick(self):
        ts = []
        for i in range(200, 305):
            self.add(i, 3600, "done", "a reply")
            ts.append(self.rtask(i))
        held = lambda: sum("hold" in t for t in ts)
        self.shadow()
        self.assertEqual(held(), 100)
        self.shadow()
        self.assertEqual(held(), 105)


if __name__ == "__main__":
    unittest.main()
