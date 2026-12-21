#!/usr/bin/env python3
"""Tests for modules/sync/shadow.py (#1836).
Run: python3 -I tests/sync/test_shadow.py   Env SYNC_DIR: mutated copy."""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.environ.get("SYNC_DIR") or os.path.join(ROOT, "modules", "sync"))
import shadow  # noqa: E402

CARDS = {1: {"column": "Queued", "labels": []}, 2: {"column": "Now", "labels": []},
         3: {"column": "Done", "labels": ["blocked"]}, 4: {"column": "Queued", "labels": []}}


def read(c):
    return CARDS.get(c, {"column": None, "labels": []})


def t(card, state, **p):
    return {"state": state, "payload": dict(card=card, **p)}


def w(col, add=(), rem=()):
    return {"column": col, "add": list(add), "remove": list(rem)}


class T(unittest.TestCase):
    def classes(self, tasks, old):
        return {r["key"]: r["class"] for r in shadow.compare(tasks, read, old, 100)}

    def test_classes(self):
        got = self.classes(
            [t(1, "claimed"), t(2, "claimed"), t(3, "done"), t(4, "claimed")],
            {1: w("Now"), 3: w(None, rem=["blocked"]), 5: w("Queued"), 4: w("Done")})
        self.assertEqual(got, {"card:1": "match", "card:2": "match",
                               "card:3": "match", "card:4": "differs",
                               "card:5": "missing"})

    def test_extra_and_missing(self):
        got = self.classes([t(1, "claimed")], {})
        self.assertEqual(got["card:1"], "extra")
        got = self.classes([t(2, "claimed")], {2: w("Now")})
        self.assertEqual(got["card:2"], "missing")

    def test_unowned_label_ignored_in_match(self):
        got = self.classes([t(1, "claimed")], {1: w("Now", add=["bug"])})
        self.assertEqual(got["card:1"], "match")

    def test_unsafe_when_sync_touches_other_label(self):
        orig = shadow.sync.diff
        shadow.sync.diff = lambda *a: ("Now", ["bug"], [])
        try:
            got = self.classes([t(1, "claimed")], {1: w("Now")})
        finally:
            shadow.sync.diff = orig
        self.assertEqual(got["card:1"], "unsafe")

    def test_ledger_format(self):
        r = shadow.compare([t(1, "claimed")], read, {}, 100)[0]
        self.assertEqual(sorted(r), ["at", "class", "key", "new", "old", "pair"])
        self.assertEqual((r["pair"], r["at"], r["class"] in shadow.ledger.CLASSES),
                         ("board", 100, True))
        self.assertEqual(shadow.ledger.to_journal(r)["task"], "shadow-board")

    def test_each_card_once(self):
        rows = shadow.compare([t(1, "claimed"), t(1, "claimed")], read, {}, 1)
        self.assertEqual(len(rows), 1)


if __name__ == "__main__":
    unittest.main()
