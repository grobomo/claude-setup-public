"""Tests for modules/phase5/shadow_tick.py (#2150).
Run: python3 -I tests/phase5/test_shadow_tick.py
Env SHADOW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import os
import sqlite3
import shutil
import tempfile
import time
import unittest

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


class FakeHub:
    """post() like HubClient; keeps everything by Idempotency-Key."""
    def __init__(self):
        self.by_key, self.writes = {}, []

    def post(self, path, body, key=None):
        self.writes.append(path)
        if key in self.by_key:
            return 200, self.by_key[key]
        self.by_key[key] = {"id": "t%d" % len(self.by_key), "path": path, "body": body}
        return 201, self.by_key[key]

    def count(self, path):
        return len({k for k, v in self.by_key.items() if v["path"] == path})


class Tick(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.state = os.path.join(self.d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        self.db = os.path.join(self.d, "s.db")
        c = sqlite3.connect(self.db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT, issue INTEGER,"
                  " title TEXT, body TEXT, created TEXT, status TEXT, note TEXT, repo TEXT)")
        ts = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - 40 * 60))
        c.execute("INSERT INTO items VALUES(7,'k','comment',5,'t','hello',?, 'done','a reply','o/r')", (ts,))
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

    def switch(self, word):
        with open(os.path.join(self.state, "cutover", "replies"), "w") as f:
            f.write(word + "\n")

    def tick(self):
        return st.tick(self.hub, self.db, self.box, NOW, self.state)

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
        self.assertTrue(set(self.hub.writes) <= {"/tasks", "/deadlines", "/journal"})

    def test_replay_makes_nothing_new(self):
        self.switch("shadow")
        self.tick()
        self.tick()
        self.assertEqual(self.hub.count("/tasks"), 1)
        self.assertEqual(self.hub.count("/journal"), 1)
        self.assertEqual(len(os.listdir(self.box)), 1)


if __name__ == "__main__":
    unittest.main()
