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
                t = {"id": "t%d" % (len(self.tasks) + 1)}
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
        raise AssertionError(path)

    def get(self, path):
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
                  " title TEXT, body TEXT, created TEXT, status TEXT, note TEXT, repo TEXT)")
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 40 * 60))
        c.execute("INSERT INTO items VALUES(1,'k','comment',5,'t','hi',?,'done','a reply','o/r')", (ts,))
        c.execute("INSERT INTO items VALUES(2,'k','comment',5,'t','hi',?,'new',NULL,'o/r')", (ts,))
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


if __name__ == "__main__":
    unittest.main()
