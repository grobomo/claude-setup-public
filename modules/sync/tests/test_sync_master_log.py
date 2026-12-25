#!/usr/bin/env python3
"""Tests: sync writes card.opened / card.moved (#2939).
Run: python3 -I modules/sync/tests/test_sync_master_log.py"""
import json, os, shutil, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
sys.path.insert(0, os.environ.get("SYNC_DIR") or os.path.join(ROOT, "modules", "sync"))
os.environ["MASTER_LOG_JOURNAL"] = "0"
import sync, shadow  # noqa: E402


def task(card, state):
    return {"state": state, "payload": {"card": card}}


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        os.environ["MASTER_LOG_DIR"] = self.d
        self.cards = {}

    def read(self, c):
        return {"column": self.cards.get(c), "labels": []}

    def write(self, c, col, add, rem):
        if col:
            self.cards[c] = col
        return True

    def lines(self):
        p = os.path.join(self.d, "master.jsonl")
        return [json.loads(x) for x in open(p)] if os.path.exists(p) else []

    def run_sync(self, ts, **kw):
        return sync.reconcile(ts, kw.get("read", self.read), kw.get("write", self.write))

    def test_opened_moved_noop(self):
        self.run_sync([task(7, "ready")])
        ls = self.lines()
        self.assertEqual([(x["kind"], x["subject"]) for x in ls], [("card.opened", "7")])
        self.run_sync([task(7, "ready")])
        self.assertEqual(len(self.lines()), 1)  # no-op sync: nothing
        self.run_sync([task(7, "claimed")])
        ls = self.lines()
        self.assertEqual([x["kind"] for x in ls], ["card.opened", "card.moved"])
        self.assertIn("Queued -> Now", ls[1]["msg"])

    def test_shadow_writes_nothing(self):
        shadow.compare([task(8, "ready")], self.read, {}, 0)
        self.assertEqual(self.lines(), [])

    def test_failed_write_logs_nothing(self):
        self.run_sync([task(9, "ready")], write=lambda *a: False)
        self.assertEqual(self.lines(), [])

    def test_log_failure_does_not_stop_sync(self):
        old = sync.MASTER_LOG
        sync.MASTER_LOG = "/nonexistent/master-log"
        try:
            r = self.run_sync([task(10, "ready")])
        finally:
            sync.MASTER_LOG = old
        self.assertEqual(r, {"writes": 1, "failed": []})


if __name__ == "__main__":
    unittest.main()
