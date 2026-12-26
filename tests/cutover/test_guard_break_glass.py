#!/usr/bin/env python3
"""#3304: guard journals each break-glass use (hub entry, or a spool line if the hub is down)."""
import json
import os
import shutil
import sys
import tempfile
import unittest
os.environ["HUB_AGENT_TOKEN"] = "cutover"
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "cutover"))
import cutover  # noqa: E402


class T(unittest.TestCase):
    def setUp(self):
        self.st = tempfile.mkdtemp()
        self.sent = []
        self.real = cutover._journal
        cutover._journal = lambda sock, e: (self.sent.append(e), self.up)[1]
        self.up = True
        os.environ["CUTOVER_HUB_SOCKET"] = "/nonexistent"
        self.old_bg = os.environ.pop("BREAK_GLASS", None)

    def tearDown(self):
        cutover._journal = self.real
        os.environ.pop("BREAK_GLASS", None)
        if self.old_bg is not None:
            os.environ["BREAK_GLASS"] = self.old_bg
        shutil.rmtree(self.st)

    def spool(self):
        p = os.path.join(self.st, "cutover", cutover.SPOOL)
        return open(p).read().splitlines() if os.path.exists(p) else []

    def test_new_with_break_glass_journals_once(self):
        cutover.set_word("replies", "new", self.st, sock="x")
        self.sent.clear()
        os.environ["BREAK_GLASS"] = "1"
        self.assertTrue(cutover.guard("replies", "bob", "label", self.st))
        self.assertEqual(len(self.sent), 1)
        e = self.sent[0]
        self.assertEqual(e["type"], "break_glass")
        self.assertEqual((e["body"]["pair"], e["body"]["who"], e["body"]["what"]),
                         ("replies", "bob", "label"))
        self.assertIn("at", e["body"])
        self.assertIn("break-glass", open(os.path.join(self.st, "cutover", "guard.log")).read())

    def test_hub_down_spools_one_line(self):
        cutover.set_word("replies", "new", self.st, sock="x")
        self.up = False
        n = len(self.spool())
        os.environ["BREAK_GLASS"] = "1"
        cutover.guard("replies", "bob", "label", self.st)
        lines = self.spool()
        self.assertEqual(len(lines), n + 1)
        self.assertEqual(json.loads(lines[-1])["type"], "break_glass")

    def test_skipped_journals_nothing(self):
        cutover.set_word("replies", "new", self.st, sock="x")
        self.sent.clear()
        self.assertFalse(cutover.guard("replies", "bob", "label", self.st))
        self.assertEqual(self.sent, [])

    def test_old_switch_journals_nothing(self):
        os.environ["BREAK_GLASS"] = "1"
        self.assertTrue(cutover.guard("replies", "bob", "label", self.st))
        self.assertEqual(self.sent, [])
        self.assertEqual(self.spool(), [])


if __name__ == "__main__":
    unittest.main()
