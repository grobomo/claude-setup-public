#!/usr/bin/env python3
"""A claim of a held task is refused with 409 (#2267). Real routes, temp db.
Run: python3 -I tests/hub/test_claim_held.py"""
import os, sys, tempfile, threading, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "hub"))
import hub, routes, store  # noqa: E402


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        s = store.Store(os.path.join(self.d.name, "h.db"), hub.Clock())
        self.r = routes.Routes(s, threading.Condition(s.lock), None)
        self.addCleanup(self.d.cleanup)

    def claim(self, tid):
        try:
            return self.r.r_post_tasks_id_claim("w", {"id": tid}, {}, {"ttl": 60})[0]
        except routes.HubError as e:
            return str(e)

    def test_held_claim_is_409_and_task_stays_ready(self):
        tid = self.r.r_post_tasks("w", {}, {}, {"title": "x", "hold": "imported"})[1]["id"]
        self.assertIn("conflict", self.claim(tid))
        self.assertEqual(self.r.r_get_tasks("w", {}, {}, None)[1]["tasks"][0]["state"], "ready")

    def test_cleared_hold_can_be_claimed(self):
        tid = self.r.r_post_tasks("w", {}, {}, {"title": "x", "hold": "why"})[1]["id"]
        self.assertIn("conflict", self.claim(tid))
        self.r.r_post_tasks_id_hold("w", {"id": tid}, {}, {})
        self.assertEqual(self.claim(tid), 201)

    def test_unheld_claim_is_201(self):
        tid = self.r.r_post_tasks("w", {}, {}, {"title": "x"})[1]["id"]
        self.assertEqual(self.claim(tid), 201)


if __name__ == "__main__":
    unittest.main()
