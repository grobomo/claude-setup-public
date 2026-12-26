"""Replies shadow spends drafts on items that can still be compared (#2691).
Run: python3 -I tests/phase5/test_shadow_draft_order.py
Env SHADOW_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import os
import shutil
import sqlite3
import tempfile
import time
import unittest

os.environ["PHASE5_SAMPLE_PCT"] = "100"  # every item, as before the sample (#3070)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
REL = ("modules", "phase5", "shadow_tick.py")
spec = importlib.util.spec_from_file_location(
    "shadow_tick", os.environ.get("SHADOW_TICK_PATH", os.path.join(ROOT, *REL)))
st = importlib.util.module_from_spec(spec)
st.__dict__["__file__"] = os.path.join(ROOT, *REL)
spec.loader.exec_module(st)
NOW = int(time.time())


class Hub:
    def __init__(self):
        self.keys, self.n = {}, 0

    def post(self, path, body, key=None):
        if key not in self.keys:
            self.n += 1
            self.keys[key] = (201, {"id": "t%d" % self.n})
        return self.keys[key]

    def get(self, path):
        return 200, {"cases": []}


def ts(age):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(NOW - age))


class Order(unittest.TestCase):
    def setUp(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        self.state = os.path.join(d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        with open(os.path.join(self.state, "cutover", "replies"), "w") as f:
            f.write("shadow\n")
        self.db, self.box = os.path.join(d, "s.db"), os.path.join(d, "box")
        c = sqlite3.connect(self.db)
        c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT, kind TEXT,"
                  " issue INTEGER, title TEXT, body TEXT, created TEXT, status TEXT,"
                  " note TEXT, repo TEXT, closed_at TEXT)")
        c.commit()
        c.close()
        self.log, cmd = os.path.join(d, "calls"), os.path.join(d, "draft")
        with open(cmd, "w") as f:  # logs the item body it drafts
            f.write("#!/bin/sh\ntail -n1 >> %s\necho >> %s\necho draft\n" % (self.log, self.log))
        os.chmod(cmd, 0o755)
        for k, v in (("PHASE5_DRAFT_CMD", cmd), ("REPLIES_SHADOW_CHECK", "true"),
                     ("PHASE5_DRAFT_MAX", "1")):
            os.environ[k] = v
            self.addCleanup(os.environ.pop, k, None)
        st.limiter.read_mem_kb = lambda *a: 8000 * 1024
        self.hub = Hub()

    def add(self, i, age, status="new", note=None):
        c = sqlite3.connect(self.db)
        c.execute("INSERT INTO items VALUES(?,'k','comment',5,'t',?,?,?,?,'o/r',NULL)",
                  (i, "body-%d" % i, ts(age), status, note))
        c.commit()
        c.close()

    def drafted(self):
        if not os.path.exists(self.log):
            return []
        return [x for x in open(self.log).read().split() if x]

    def tick(self):
        return st.tick(self.hub, self.db, self.box, NOW, self.state)

    def test_acted_items_first_oldest_first(self):  # #3057
        for i in range(1, 401):  # 400 untouched items, oldest = id 1
            self.add(i, 23 * 3600 - i * 60)
        self.add(401, 60, "done", "a reply")  # acted on, newest
        self.add(402, 90 * 60, "done", "a reply")  # acted on, oldest
        os.environ["PHASE5_DRAFT_MAX"] = "3"
        self.tick()
        self.assertEqual(self.drafted(), ["body-402", "body-401", "body-1"])

    def test_no_draft_on_item_with_ledger_row(self):
        self.add(1, 3 * 3600, "done", "a reply")  # gets a "missing" row now
        rows = self.tick()
        self.assertEqual([r["class"] for r in rows], ["match"])  # drafted (budget 1)
        self.add(2, 3 * 3600, "done", "a reply")
        os.environ["PHASE5_DRAFT_MAX"] = "0"
        rows = self.tick()  # no budget: item 2 gets its "missing" row
        self.assertIn(("2", "missing"), [(r["key"], r["class"]) for r in rows])
        os.environ["PHASE5_DRAFT_MAX"] = "1"
        self.tick()  # item 2 has a row: a draft would be a dropped repeat
        self.assertEqual(self.drafted(), ["body-1"])

    def test_no_draft_on_merged_item(self):
        self.add(1, 40 * 60, "done", "merged into 2")
        self.add(2, 50 * 60)
        self.tick()
        self.assertEqual(self.drafted(), ["body-2"])  # merged item 1 is skipped

    def test_merged_item_gets_no_ledger_row(self):  # card MI, #1728
        self.add(1, 3 * 3600, "done", "merged into 2")
        self.add(2, 3 * 3600, "done", "a reply")
        st.ledger.ShadowOutbox(self.box).send("item-1", "draft", "d")
        rows = self.tick()
        keys = [r["key"] for r in rows]
        self.assertNotIn("1", keys)
        self.assertIn("2", keys)

    def test_reply_task_for_every_item(self):
        self.add(1, 60, "done", "merged into 2")
        self.add(2, 120)
        self.tick()
        self.assertIn("reply-1", self.hub.keys)
        self.assertIn("reply-2", self.hub.keys)


if __name__ == "__main__":
    unittest.main()
