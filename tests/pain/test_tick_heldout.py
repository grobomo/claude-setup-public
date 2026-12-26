#!/usr/bin/env python3
"""Tick runs heldout_import and heldout_leak (#3248).
usage: python3 -I tests/pain/test_tick_heldout.py"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TICK = os.path.join(HERE, "..", "..", "modules", "pain", "scorer", "tick.py")
TOK = "a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6"
SCN = {"sensor": "s1", "token": TOK, "input": {"a": "x"}}


class T(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.state = os.path.join(self.d, "state")
        self.inbox = os.path.join(self.d, "inbox")
        os.makedirs(self.state)
        os.makedirs(self.inbox)
        self.store = os.path.join(self.state, "heldout")
        self.prs = os.path.join(self.d, "prs.json")
        self.put_prs("nothing here")
        with open(os.path.join(self.inbox, "one.json"), "w") as f:
            json.dump(SCN, f)

    def put_prs(self, body):
        with open(self.prs, "w") as f:
            json.dump([{"number": 1, "title": "t", "body": body,
                        "mergedAt": "2026-12-01T00:00:00Z",
                        "comments": [], "reviews": []}], f)

    def tick(self, inbox=None):
        return subprocess.run(
            [sys.executable, "-I", TICK, "--state", self.state, "--prs",
             self.prs, "--inbox", inbox or self.inbox],
            capture_output=True, text=True)

    def chain_len(self):
        with open(os.path.join(self.state, "chain-0001.log")) as f:
            return len(f.readlines())

    def count(self, sub):
        p = os.path.join(self.store, sub)
        return len(os.listdir(p)) if os.path.isdir(p) else 0

    def test_import_once(self):
        self.assertEqual(self.tick().returncode, 0)
        self.assertEqual(self.count("active"), 1)
        r = self.tick()
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.count("active"), 1)
        self.assertIn("imported 0", r.stdout)
        self.assertEqual(self.chain_len(), 2)

    def test_leaked_token_retired(self):
        self.tick()
        self.put_prs("oops " + TOK)
        r = self.tick()
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.count("active"), 0)
        self.assertEqual(self.count("retired"), 1)
        self.assertNotIn(TOK, r.stdout + r.stderr)

    def test_failing_import_still_appends(self):
        bad = os.path.join(self.d, "notadir")
        open(bad, "w").close()
        r = self.tick(bad)
        self.assertEqual(r.returncode, 0)
        self.assertIn("heldout import failed", r.stderr)
        self.assertEqual(self.chain_len(), 1)

    def test_failing_leak_still_appends(self):
        with open(self.prs, "w") as f:
            f.write("{}")  # not a list: the leak check cannot run
        # count_file may refuse it too, so give the tick a good list file
        # for counting and a broken canary copy for the leak check.
        self.put_prs("x")
        os.makedirs(self.store)
        os.makedirs(os.path.join(self.store, "active"))
        os.chmod(os.path.join(self.store, "active"), 0o000)
        self.addCleanup(os.chmod, os.path.join(self.store, "active"), 0o700)
        r = self.tick()
        self.assertEqual(r.returncode, 0)
        self.assertIn("heldout import failed", r.stderr)
        self.assertIn("heldout leak failed", r.stderr)
        self.assertEqual(self.chain_len(), 1)


if __name__ == "__main__":
    unittest.main()
