#!/usr/bin/env python3
"""Tests for modules/cutover (#1799). Run: python3 -I tests/cutover/test_cutover.py
Env CUTOVER_DIR: use a mutated copy of modules/cutover."""
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest
import warnings
os.environ["HUB_AGENT_TOKEN"] = "cutover"  # test-mode hub: the token names the agent (#2649)

warnings.simplefilter("ignore")
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
MOD = os.environ.get("CUTOVER_DIR") or os.path.join(ROOT, "modules", "cutover")
sys.path.insert(0, MOD)
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import cutover  # noqa: E402
import hubclient  # noqa: E402


class T(unittest.TestCase):
    def setUp(self):
        self.st = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.st, True)

    def raw(self, pair, text):
        os.makedirs(os.path.join(self.st, "cutover"), exist_ok=True)
        with open(os.path.join(self.st, "cutover", pair), "w") as f:
            f.write(text)

    def test_missing_and_empty_read_old(self):
        self.assertEqual(cutover.get("replies", self.st), "old")
        self.raw("replies", "")
        self.assertEqual(cutover.get("replies", self.st), "old")

    def test_unknown_value_reads_old_and_is_not_new(self):
        for junk in ("maybe\n", "NEW", "new now", "\x00", "1"):
            self.raw("review", junk)
            self.assertEqual(cutover.get("review", self.st), "old", junk)
            self.assertFalse(cutover.is_new("review", self.st), junk)

    def test_is_new_table(self):
        for w, want in (("old", False), ("shadow", False), ("new", True), ("retired", True)):
            self.raw("builds", w + "\n")
            self.assertEqual(cutover.is_new("builds", self.st), want, w)

    def test_bad_pair_and_word_refused(self):
        with self.assertRaises(ValueError):
            cutover.get("../x", self.st)
        with self.assertRaises(ValueError):
            cutover.set_word("replies", "maybe", self.st)
        self.assertFalse(os.path.exists(os.path.join(self.st, "cutover", "replies")))

    def test_write_is_atomic_rename(self):
        calls = []
        real = os.rename
        def spy(a, b):
            calls.append((a, b, open(a).read()))
            return real(a, b)
        os.rename = spy
        try:
            cutover.set_word("replies", "shadow", self.st)
        finally:
            os.rename = real
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][1], os.path.join(self.st, "cutover", "replies"))
        self.assertEqual(calls[0][2], "shadow\n")
        left = [n for n in os.listdir(os.path.join(self.st, "cutover")) if n.endswith(".tmp")]
        self.assertEqual(left, [])

    def test_hub_down_writes_spool_line(self):
        how = cutover.set_word("replies", "new", self.st, sock=os.path.join(self.st, "none.sock"))
        self.assertEqual(how, "spool")
        self.assertEqual(cutover.get("replies", self.st), "new")
        lines = open(os.path.join(self.st, "cutover", "spool.jsonl")).read().splitlines()
        e = json.loads(lines[0])
        self.assertEqual((e["type"], e["task"], e["body"]["from"], e["body"]["to"]),
                         ("cutover", "cutover:replies", "old", "new"))

    def test_no_socket_configured_spools(self):
        os.environ.pop("CUTOVER_HUB_SOCKET", None)
        self.assertEqual(cutover.set_word("builds", "shadow", self.st), "spool")

    def test_hub_up_writes_journal_entry(self):
        sock = os.path.join(self.st, "hub.sock")
        p = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                              "--socket", sock, "--test-mode"])
        self.addCleanup(p.kill)
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(sock)
                s.close()
                break
            except OSError:
                threading.Event().wait(0.1)
        self.assertEqual(cutover.set_word("review", "shadow", self.st, sock=sock), "journal")
        st, out = hubclient.call(sock, "GET", "/journal?task=cutover:review")
        self.assertEqual(st, 200)
        self.assertEqual(out["entries"][0]["body"]["to"], "shadow")
        self.assertFalse(os.path.exists(os.path.join(self.st, "cutover", "spool.jsonl")))

    def test_shell_tool(self):
        env = dict(os.environ, CUTOVER_STATE=self.st)
        env.pop("CUTOVER_HUB_SOCKET", None)
        tool = os.path.join(ROOT, "tools", "cutover")
        def run(*a):
            return subprocess.run([tool] + list(a), env=env, capture_output=True, text=True)
        self.assertEqual(run("is-new", "replies").returncode, 1)
        self.assertEqual(run("replies", "new").returncode, 0)
        self.assertEqual(run("is-new", "replies").returncode, 0)
        self.assertEqual(run("get", "replies").stdout.strip(), "new")
        self.assertEqual(run("replies", "retired").returncode, 0)
        self.assertEqual(run("is-new", "replies").returncode, 0)
        self.assertNotEqual(run("nope", "new").returncode, 0)
        self.assertNotEqual(run("replies", "bogus").returncode, 0)

    def test_hold_passes_fall_back_to_hub_socket(self):
        """#2765: CUTOVER_HUB_SOCKET unset, HUB_SOCKET set: both passes
        reach the hub at HUB_SOCKET (exit 0, no error)."""
        hub = os.path.join(self.st, "fallback-hub.sock")
        p = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                              "--socket", hub, "--test-mode"])
        self.addCleanup(p.kill)
        for _ in range(100):
            try:
                c = socket.socket(socket.AF_UNIX)
                c.connect(hub)
                c.close()
                break
            except OSError:
                threading.Event().wait(0.1)
        env = dict(os.environ, CUTOVER_STATE=self.st, HUB_SOCKET=hub)
        env.pop("CUTOVER_HUB_SOCKET", None)
        tool = os.path.join(ROOT, "tools", "cutover")
        fake = os.path.join(self.st, "prs")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\necho '[]'\n")
        os.chmod(fake, 0o755)
        env.update(ROUTE_PRS_CMD=fake, ROUTE_DB=os.path.join(self.st, "none.db"))
        for a in (("release-pass", "1"), ("rehold-pass",)):
            r = subprocess.run([tool, *a], env=env, capture_output=True, text=True)
            out = r.stdout + r.stderr
            self.assertEqual(r.returncode, 0, (a, out))
            self.assertNotIn("nothing released", out, (a, out))
            self.assertNotIn("is not set", out, (a, out))

    def test_clear_hold_bad_card_prints_usage(self):
        """#2289: a non-number card exits 2 with usage, before any hub call:
        the socket path is set but missing, so a hub call would say so."""
        env = dict(os.environ, CUTOVER_STATE=self.st,
                   CUTOVER_HUB_SOCKET=os.path.join(self.st, "no-hub.sock"))
        tool = os.path.join(ROOT, "tools", "cutover")
        def run(*a):
            return subprocess.run([tool] + list(a), env=env, capture_output=True, text=True)
        for bad in ("abc", "#", "#12x", "-5"):
            r = run("clear-hold", bad)
            self.assertEqual(r.returncode, 2, (bad, r.stdout, r.stderr))
            self.assertIn("usage: cutover clear-hold N", r.stderr)
            self.assertNotIn("no-hub.sock", r.stdout + r.stderr)
            self.assertNotIn("Traceback", r.stderr)
        # A valid number passes the check and reaches the (missing) hub.
        for good in ("123", "#123"):
            r = run("clear-hold", good)
            self.assertEqual(r.returncode, 1, (good, r.stdout, r.stderr))
            self.assertIn("clear-hold:", r.stdout)
            self.assertNotIn("usage:", r.stderr)


if __name__ == "__main__":
    unittest.main()
