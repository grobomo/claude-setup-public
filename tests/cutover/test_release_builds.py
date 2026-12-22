#!/usr/bin/env python3
"""Tests for the builds release of imported holds (#1924).
Run: python3 -I tests/cutover/test_release_builds.py
Env CUTOVER_DIR: use a mutated copy of modules/cutover."""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
MOD = os.environ.get("CUTOVER_DIR") or os.path.join(ROOT, "modules", "cutover")
sys.path.insert(0, MOD)
import cutover  # noqa: E402


def card(i, p, **kw):
    d = {"id": i, "priority": p, "hold": "imported"}
    d.update(kw)
    return d


class T(unittest.TestCase):
    def setUp(self):
        self.st = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.st, True)
        self.held = [card(10, 2), card(11, 0), card(12, 3), card(13, 1)]

    def rel(self, held, n):
        return cutover.release_builds(held, n, self.st)

    def test_not_new_releases_nothing(self):
        self.assertEqual(self.rel(self.held, 4), [])
        cutover.set_word("builds", "shadow", self.st)
        self.assertEqual(self.rel(self.held, 4), [])

    def test_two_slots_priority_order(self):
        cutover.set_word("builds", "new", self.st)
        self.assertEqual(self.rel(self.held, 2), [11, 13])

    def test_rerun_no_repeat_and_only_as_slots_free(self):
        cutover.set_word("builds", "new", self.st)
        self.assertEqual(self.rel(self.held, 2), [11, 13])
        self.assertEqual(self.rel(self.held, 0), [])
        self.assertEqual(self.rel(self.held, 1), [10])  # stale list: 11, 13 not repeated
        self.assertEqual(self.rel(self.held, 5), [12])
        self.assertEqual(self.rel(self.held, 5), [])

    def test_skips_live_run_open_pr_and_other_holds(self):
        cutover.set_word("builds", "new", self.st)
        held = [card(1, 0, live_router_run=True), card(2, 0, open_pr=True),
                card(3, 0, hold="manual"), card(4, 1)]
        self.assertEqual(self.rel(held, 4), [4])

    def test_priority_ties_by_id_and_duplicates(self):
        cutover.set_word("builds", "new", self.st)
        held = [card(7, 1), card(5, 1), card(5, 1)]
        self.assertEqual(self.rel(held, 3), [5, 7])

    def test_switch_old_new_old_new(self):
        cutover.set_word("builds", "new", self.st)
        self.assertEqual(self.rel(self.held, 2), [11, 13])
        self.assertEqual(cutover.rehold_builds([], self.st), [])  # still new
        cutover.set_word("builds", "old", self.st)
        self.assertEqual(self.rel(self.held, 2), [])
        # 10 and 12 are still held; 11 and 13 come back
        self.assertEqual(cutover.rehold_builds([10, 12], self.st), [11, 13])
        self.assertEqual(cutover.rehold_builds([], self.st), [])  # nothing twice
        cutover.set_word("builds", "new", self.st)
        self.assertEqual(self.rel(self.held, 2), [11, 13])

    def test_rehold_skips_already_held(self):
        cutover.set_word("builds", "new", self.st)
        self.rel(self.held, 2)
        cutover.set_word("builds", "old", self.st)
        self.assertEqual(cutover.rehold_builds([11, 10], self.st), [13])

    def test_cli(self):
        env = dict(os.environ, CUTOVER_STATE=self.st)
        tool = os.path.join(ROOT, "tools", "cutover")
        subprocess.check_call([tool, "builds", "new"], env=env, stdout=subprocess.DEVNULL)
        r = subprocess.run([tool, "release-builds", "2"], env=env, text=True, capture_output=True,
                           input='[{"id":4,"priority":1,"hold":"imported"},'
                                 '{"id":3,"priority":0,"hold":"imported"},'
                                 '{"id":9,"priority":2,"hold":"imported"}]')
        self.assertEqual(r.stdout.split(), ["3", "4"], r.stderr)


if __name__ == "__main__":
    unittest.main()
