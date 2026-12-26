#!/usr/bin/env python3
"""Cross-module test (#2173): a task made by the REAL import_board.py is found by
builds_tick.would_start, sync.want and shim.wanted; a blocked label set only by a
board.update journal entry (follow.py) makes the pick unsafe.
Run: python3 -W ignore -I tests/phase5/test_builds_tick_import.py
Env MODULES_DIR: use a mutated copy of modules/ (tools/run-mutation)."""
import importlib.util
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import unittest

os.environ["HUB_AGENT_TOKEN"] = "0a0b0c"  # the account token the clients send (#2686)
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
MOD = os.environ.get("MODULES_DIR") or os.path.join(ROOT, "modules")
sys.path.insert(0, os.path.join(ROOT, "tests", "harness"))
import hubclient  # noqa: E402


def load(name, *parts):
    s = importlib.util.spec_from_file_location(name, os.path.join(MOD, *parts))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


class T(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp()
        cls.sock = os.path.join(cls.tmp, "hub.sock")
        cls.proc = subprocess.Popen([sys.executable, os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                                     "--socket", cls.sock, "--test-mode"])
        for _ in range(100):
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(cls.sock)
                s.close()
                break
            except OSError:
                threading.Event().wait(0.1)
        hubclient.call(cls.sock, "POST", "/_test/reset", {})
        r = subprocess.run([sys.executable, "-I", os.path.join(MOD, "ingest", "import_board.py"),
                            "--socket", cls.sock, "--export",
                            os.path.join(ROOT, "tests", "ingest", "fixtures", "board-export.json")],
                           capture_output=True, text=True)
        assert r.returncode == 0, r.stdout + r.stderr
        st, out = hubclient.call(cls.sock, "GET", "/tasks")
        cls.tasks = out["tasks"]

    @classmethod
    def tearDownClass(cls):
        cls.proc.kill()
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def open_tasks(self):
        # the importer makes closed cards done; the ready ones are the open ones
        t = [x for x in self.tasks if x["state"] == "ready"]
        self.assertTrue(t)
        return t

    def test_would_start_finds_imported_cards(self):
        bt = load("builds_tick", "phase5", "builds_tick.py")
        ids, facts = bt.would_start(self.open_tasks())
        want = sorted(x["payload"]["board_card"] for x in self.open_tasks()
                      if "worker-ok" in (x["payload"].get("labels") or [])
                      and not {"blocked", "manager"} & set(x["payload"].get("labels") or []))
        self.assertEqual(sorted(ids), want)  # #3337: only builder tasks
        self.assertEqual(set(facts), {x["payload"]["board_card"] for x in self.open_tasks()})

    def test_sync_and_shim_find_imported_cards(self):
        sy = load("sync_core", "sync", "sync.py")
        sys.path.insert(0, os.path.join(MOD, "sync"))
        shim = load("shim_mod", "sync", "shim.py")
        for t in self.open_tasks():
            n = t["payload"]["board_card"]
            self.assertEqual(sy.want(t)[0], n)
            self.assertEqual(shim.wanted({"type": "task.created"}, t), (n, "Queued"))

    def test_blocked_only_in_journal_is_not_listed(self):
        bt = load("builds_tick", "phase5", "builds_tick.py")
        t = self.open_tasks()[0]
        n = t["payload"]["board_card"]

        def entries(tid):
            st, out = hubclient.call(self.sock, "GET", "/journal?task=%s" % tid)
            return out["entries"]
        hubclient.call(self.sock, "POST", "/journal",
                       {"task": t["id"], "type": "board.update", "body": {"labels": ["blocked"]}})
        ids, facts = bt.would_start(self.open_tasks(), entries)
        self.assertTrue(facts[n]["blocked"])
        self.assertNotIn(n, ids)  # #3337: blocked is never a builder task
        rows = bt.shadow.compare_tick(ids, [n], facts, 9, 1)  # the router started it anyway
        self.assertEqual({r["key"]: r["class"] for r in rows}["card:%s" % n], "differs")


if __name__ == "__main__":
    unittest.main()
