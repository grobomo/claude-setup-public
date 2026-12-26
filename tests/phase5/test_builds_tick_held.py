"""Builds shadow skips held tasks except hold "imported" (#2267).
Run: python3 -I tests/phase5/test_builds_tick_held.py
Env BUILDS_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.join(HERE, "..", "..", "modules", "phase5", "builds_tick.py")
spec = importlib.util.spec_from_file_location("builds_tick", os.environ.get("BUILDS_TICK_PATH", REAL))
bt = importlib.util.module_from_spec(spec)
bt.__dict__["__file__"] = REAL
spec.loader.exec_module(bt)


def task(card, hold=None):
    t = {"id": "t%d" % card, "created_at": card, "payload": {"card": card, "labels": ["worker-ok"]}}
    if hold:
        t["hold"] = hold
    return t


class Held(unittest.TestCase):
    def ids(self, *tasks):
        return bt.would_start(list(tasks))[0]

    def test_no_hold_is_listed(self):
        self.assertEqual(self.ids(task(1)), [1])

    def test_imported_hold_is_listed(self):
        self.assertEqual(self.ids(task(1, "imported")), [1])

    def test_other_hold_is_skipped(self):
        self.assertEqual(self.ids(task(1, "waiting"), task(2, "imported"), task(3)), [2, 3])
        self.assertNotIn(1, bt.would_start([task(1, "x")])[1])


if __name__ == "__main__":
    unittest.main()
