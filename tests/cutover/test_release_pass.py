#!/usr/bin/env python3
"""Tests for the hub release and rehold passes (#1944).
Run: python3 -I tests/cutover/test_release_pass.py
Env CUTOVER_DIR: use a mutated copy of modules/cutover."""
import os
import shutil
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
MOD = os.environ.get("CUTOVER_DIR") or os.path.join(ROOT, "modules", "cutover")
sys.path.insert(0, MOD)
import cutover  # noqa: E402


class FakeHub:
    """GET /tasks and POST /tasks/ID/hold; FAIL: task ids whose hold write errors."""
    def __init__(self, tasks):
        self.tasks = {t["id"]: t for t in tasks}
        self.fail = set()
        self.writes = []

    def __call__(self, sock, method, path, body=None):
        if method == "GET" and path == "/tasks":
            return 200, {"tasks": [dict(t) for t in self.tasks.values()]}
        tid = path.split("/")[2]
        self.writes.append((tid, (body or {}).get("hold")))
        if tid in self.fail:
            return 500, {"error": "internal"}
        t = self.tasks[tid]
        t.pop("hold", None)
        if body.get("hold"):
            t["hold"] = body["hold"]
        return 200, dict(t)


def task(n, prio, hold="imported"):
    t = {"id": "t%d" % n, "payload": {"board_card": n, "priority": prio}}
    if hold:
        t["hold"] = hold
    return t


class T(unittest.TestCase):
    def setUp(self):
        self.st = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.st, True)
        self.hub = FakeHub([task(10, "P2"), task(11, "P0"), task(12, 3), task(13, "P1")])
        real = cutover._hub
        cutover._hub = self.hub
        self.addCleanup(setattr, cutover, "_hub", real)
        cutover.set_word("builds", "new", self.st)

    def held(self):
        return sorted(n for n, t in ((int(k[1:]), t) for k, t in self.hub.tasks.items())
                      if t.get("hold") == "imported")

    def rel(self, n, busy=()):
        return cutover.release_pass("s", n, set(busy), self.st)

    def test_two_slots_priority_order_hub_cleared(self):
        self.assertEqual(self.rel(2), ([11, 13], []))
        self.assertEqual(self.held(), [10, 12])
        self.assertEqual(cutover._released(self.st), [11, 13])

    def test_hub_error_leaves_unrecorded_and_held(self):
        self.hub.fail = {"t11"}
        self.assertEqual(self.rel(1), ([], [11]))
        self.assertEqual(cutover._released(self.st), [])
        self.assertIn(11, self.held())
        self.hub.fail = set()  # next pass retries it
        self.assertEqual(self.rel(1), ([11], []))

    def test_busy_cards_skipped(self):
        self.assertEqual(self.rel(2, busy=[11]), ([13, 10], []))

    def test_rerun_releases_only_new_slots(self):
        self.rel(2)
        self.assertEqual(self.rel(1), ([10], []))
        self.assertEqual(self.rel(0), ([], []))

    def test_not_new_releases_nothing(self):
        cutover.set_word("builds", "old", self.st)
        self.assertEqual(self.rel(4), ([], []))
        self.assertEqual(self.hub.writes, [])

    def test_old_new_old_new_never_double_holds(self):
        for _ in range(2):
            self.rel(2)
            cutover.set_word("builds", "old", self.st)
            self.assertEqual(cutover.rehold_pass("s", self.st), ([11, 13], []))
            self.assertEqual(self.held(), [10, 11, 12, 13])
            self.assertEqual(cutover.rehold_pass("s", self.st), ([], []))
            cutover.set_word("builds", "new", self.st)
        holds = [w for w in self.hub.writes if w[1] == "imported"]
        self.assertEqual(len(holds), 4)  # 2 cards x 2 rounds, never twice per round

    def test_rehold_error_kept_for_retry(self):
        self.rel(2)
        cutover.set_word("builds", "old", self.st)
        self.hub.fail = {"t13"}
        self.assertEqual(cutover.rehold_pass("s", self.st), ([11], [13]))
        self.assertEqual(cutover._released(self.st), [13])
        self.hub.fail = set()
        self.assertEqual(cutover.rehold_pass("s", self.st), ([13], []))
        self.assertEqual(cutover._released(self.st), [])

    def test_rehold_while_new_does_nothing(self):
        self.rel(2)
        self.assertEqual(cutover.rehold_pass("s", self.st), ([], []))

    def test_prio(self):
        self.assertEqual([cutover._prio(v) for v in (0, "P2", "3", None, "high", True)],
                         [0, 2, 3, 9, 9, 9])

    def test_clear_ask_hold(self):
        """#2250: approval/user hold cleared; imported and no-task left alone."""
        self.hub.tasks["t10"]["hold"] = "approval"
        self.assertTrue(cutover.clear_ask_hold("s", 10))
        self.assertNotIn("hold", self.hub.tasks["t10"])
        self.hub.writes.clear()
        self.assertTrue(cutover.clear_ask_hold("s", 12))  # imported: not an ask hold
        self.assertEqual(self.hub.writes, [])
        self.assertEqual(self.hub.tasks["t12"]["hold"], "imported")
        self.assertFalse(cutover.clear_ask_hold("s", 99))  # no hub task

    def test_clear_ask_hold_hub_error(self):
        self.hub.tasks["t10"]["hold"] = "user"
        self.hub.fail = {"t10"}
        self.assertFalse(cutover.clear_ask_hold("s", 10))
        self.assertEqual(self.hub.tasks["t10"]["hold"], "user")


if __name__ == "__main__":
    unittest.main()
