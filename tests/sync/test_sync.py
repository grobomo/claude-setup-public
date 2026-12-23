#!/usr/bin/env python3
"""Tests for modules/sync/sync.py (#1829). Run: python3 -I tests/sync/test_sync.py
Env SYNC_DIR: use a mutated copy of modules/sync."""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.environ.get("SYNC_DIR") or os.path.join(ROOT, "modules", "sync"))
import sync  # noqa: E402


def task(card, state, **flags):
    return {"state": state, "payload": dict(card=card, **flags)}


class Board:
    def __init__(self, cards=None, fail=0):
        self.cards = cards or {}
        self.fail = fail
        self.log = []

    def read(self, c):
        b = self.cards.get(c, {"column": None, "labels": []})
        return {"column": b["column"], "labels": list(b["labels"])}

    def write(self, c, col, add, rem):
        if self.fail:
            self.fail -= 1
            return False
        b = self.cards.setdefault(c, {"column": None, "labels": []})
        if col:
            b["column"] = col
        b["labels"] = [x for x in b["labels"] if x not in rem] + list(add)
        self.log.append((c, col, tuple(add), tuple(rem)))
        return True


class T(unittest.TestCase):
    def test_want(self):
        self.assertEqual(sync.want(task(5, "claimed")), (5, "Now", frozenset()))
        self.assertEqual(sync.want(task(5, "done", verify=True))[1], "Verify")
        self.assertEqual(sync.want(task(5, "ready", blocked=True, manager=True))[2],
                         frozenset(["blocked", "manager"]))
        for bad in (task(0, "ready"), task(True, "ready"), task(1, "weird"),
                    {"state": "ready", "payload": {}}, None):
            self.assertIsNone(sync.want(bad))

    def test_writes_then_replay_none(self):
        b = Board()
        ts = [task(1, "claimed", manager=True), task(2, "done")]
        r = sync.reconcile(ts, b.read, b.write)
        self.assertEqual((r["writes"], r["failed"]), (2, []))
        self.assertEqual(b.cards[1], {"column": "Now", "labels": ["manager"]})
        n = len(b.log)
        r = sync.reconcile(ts, b.read, b.write)
        self.assertEqual(r["writes"], 0)
        self.assertEqual(len(b.log), n)

    def test_only_differing_fields(self):
        b = Board({1: {"column": "Now", "labels": ["bug"]}})
        sync.reconcile([task(1, "claimed", blocked=True)], b.read, b.write)
        self.assertEqual(b.log, [(1, None, ("blocked",), ())])
        self.assertIn("bug", b.cards[1]["labels"])  # unowned label kept
        sync.reconcile([task(1, "ready")], b.read, b.write)
        self.assertEqual(b.log[-1], (1, "Queued", (), ("blocked",)))

    def test_retry_in_pass(self):
        b = Board(fail=2)
        r = sync.reconcile([task(1, "ready")], b.read, b.write)
        self.assertEqual((r["writes"], r["failed"]), (1, []))

    def test_failed_retried_next_pass(self):
        b = Board(fail=99)
        ts = [task(1, "ready")]
        r = sync.reconcile(ts, b.read, b.write)
        self.assertEqual(r, {"writes": 0, "failed": [1]})
        b.fail = 0
        r = sync.reconcile(ts, b.read, b.write)
        self.assertEqual((r["writes"], r["failed"]), (1, []))

    def test_read_error_and_exception(self):
        def bad_read(c):
            raise OSError("down")
        r = sync.reconcile([task(1, "ready")], bad_read, lambda *a: True)
        self.assertEqual(r["failed"], [1])

        def boom(*a):
            raise OSError("x")
        r = sync.reconcile([task(1, "ready")], Board().read, boom)
        self.assertEqual(r["failed"], [1])

    def test_duplicate_card_once(self):
        b = Board()
        sync.reconcile([task(1, "ready"), task(1, "ready")], b.read, b.write)
        self.assertEqual(len(b.log), 1)

    def test_hold_picks_the_column(self):
        """#2250: hold approval/user beats the state column; imported does not."""
        for hold, col in (("approval", "Pending approval"), ("user", "Waiting on user"),
                          ("imported", "Queued")):
            t = dict(task(7, "ready"), hold=hold)
            self.assertEqual(sync.want(t)[1], col, hold)

    def test_cleared_hold_goes_back_to_state_column(self):
        b = Board({7: {"column": "Pending approval", "labels": []}})
        sync.reconcile([task(7, "ready")], b.read, b.write)
        self.assertEqual(b.cards[7]["column"], "Queued")

    def test_hold_does_not_hide_done(self):
        t = dict(task(7, "done"), hold="approval")
        self.assertEqual(sync.want(t)[1], "Done")


if __name__ == "__main__":
    unittest.main()
