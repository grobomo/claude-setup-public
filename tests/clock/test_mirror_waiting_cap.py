#!/usr/bin/env python3
"""waiting_user keeps the newest 20 messages; waiting_user_total has the count (#2726)."""
import os, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import mirror  # noqa: E402


class Hub:
    def __init__(self, n):
        self.n = n

    def call(self, method, path, body=None, key=None):
        if path.startswith("/messages"):
            return {"messages": [{"id": "m%d" % i} for i in range(self.n)]}
        return {}


class WaitingCapTest(unittest.TestCase):
    def test_60_messages(self):
        b = mirror.read_body(Hub(60))
        self.assertEqual(len(b["waiting_user"]), 20)
        self.assertEqual(b["waiting_user"][-1]["id"], "m59")
        self.assertEqual(b["waiting_user"][0]["id"], "m40")
        self.assertEqual(b["waiting_user_total"], 60)

    def test_3_messages(self):
        b = mirror.read_body(Hub(3))
        self.assertEqual(len(b["waiting_user"]), 3)
        self.assertEqual(b["waiting_user_total"], 3)


if __name__ == "__main__":
    unittest.main()
