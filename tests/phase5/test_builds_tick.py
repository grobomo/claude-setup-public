"""Tests for modules/phase5/builds_tick.py (#2164).
Run: python3 -I tests/phase5/test_builds_tick.py
Env BUILDS_TICK_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
REAL = os.path.join(ROOT, "modules", "phase5", "builds_tick.py")
P = os.environ.get("BUILDS_TICK_PATH", REAL)
spec = importlib.util.spec_from_file_location("builds_tick", P)
bt = importlib.util.module_from_spec(spec)
bt.__dict__["__file__"] = REAL  # a mutant copy finds its sibling modules in the repo
spec.loader.exec_module(bt)
bs = bt.shadow  # a mutant of builds_shadow is tested in test_builds_shadow.py


class FakeHub:
    def __init__(self, tasks, journal=None):
        self.tasks, self.by_key, self.writes = tasks, {}, []
        self.journal = journal or {}

    def get(self, path):
        if path.startswith("/journal"):
            return 200, {"entries": self.journal.get(path.split("=", 1)[1], [])}
        return 200, {"tasks": self.tasks}

    def post(self, path, body, key=None):
        self.writes.append(path)
        if key in self.by_key:
            return 200, self.by_key[key]
        self.by_key[key] = {"path": path, "body": body}
        return 201, self.by_key[key]


def task(card, **payload):
    payload.setdefault("labels", ["worker-ok"])  # #3337: only worker-ok cards are builder tasks
    return {"id": "t%d" % card, "created_at": card, "payload": dict(card=card, **payload)}


class Tick(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.state = os.path.join(self.d, "state")
        os.makedirs(os.path.join(self.state, "cutover"))
        self.hb = os.path.join(self.d, "hb.json")
        self.heartbeat([])

    def heartbeat(self, running, t=1000):
        with open(self.hb, "w") as f:
            json.dump({"time": t, "routes": [{"card": c, "state": "running"} for c in running]}, f)

    def switch(self, word):
        with open(os.path.join(self.state, "cutover", "builds"), "w") as f:
            f.write(word + "\n")

    def run_tick(self, hub, free=4):
        return bt.tick(hub, self.hb, 2000, free, self.state)

    def classes(self, rows):
        return {r["key"]: r["class"] for r in rows}

    def test_old_gives_no_writes(self):
        self.switch("old")
        hub = FakeHub([task(1)])
        self.assertEqual(self.run_tick(hub), [])
        self.assertEqual(hub.writes, [])

    def test_blocked_is_skipped_and_own_pr_extra(self):
        self.switch("shadow")
        self.heartbeat([1])  # the router started the blocked card: differs, with the reason
        hub = FakeHub([task(1, labels=["worker-ok", "blocked"]), task(2, open_pr=True, own_pr_waiting=True)])
        rows = self.run_tick(hub)
        self.assertEqual(self.classes(rows), {"card:1": "differs", "card:2": "extra"})
        self.assertIn("blocked", [r for r in rows if r["key"] == "card:1"][0]["new"]["why"])

    def test_would_start_is_worker_ok_without_blocked_or_manager(self):  # #3337
        ts = [task(1, labels=[]), task(2), task(3, labels=["worker-ok", "manager"]),
              task(4, labels=["worker-ok", "blocked"]), task(5, labels=["worker-ok", "x"])]
        ids, facts = bt.would_start(ts)
        self.assertEqual(sorted(ids), [2, 5])
        self.assertEqual(set(facts), {1, 2, 3, 4, 5})

    def test_match_and_router_only(self):
        self.switch("shadow")
        self.heartbeat([1, 9])
        c = self.classes(self.run_tick(FakeHub([task(1)])))
        self.assertEqual(c, {"card:1": "match", "card:9": "missing"})

    def test_blocked_label_only_in_journal_is_skipped(self):
        self.switch("shadow")
        self.heartbeat([1])
        hub = FakeHub([task(1, labels=[])], {"t1": [
            {"type": "board.update", "body": {"labels": ["blocked"]}}, {"type": "other", "body": {"labels": []}}]})
        self.assertEqual(self.classes(self.run_tick(hub)), {"card:1": "differs"})

    def test_own_pr_waiting_comes_from_heartbeat_review(self):
        self.switch("shadow")
        with open(self.hb, "w") as f:
            json.dump({"time": 1000, "routes": [], "review": [{"card": 2}]}, f)
        hub = FakeHub([task(1, pr=11), task(2, pr=12)])
        self.assertEqual(self.classes(self.run_tick(hub)), {"card:1": "unsafe", "card:2": "extra"})

    def test_run_that_started_and_ended_between_ticks_is_started(self):
        self.switch("shadow")
        with open(os.path.join(self.d, "as-w1.log"), "w") as f:
            f.write("1970-01-01T00:16:00+0000\troute-1\tstart\tx\n"
                    "1970-01-01T00:16:30+0000\troute-1\tend\trc=0\n"
                    "1969-12-31T00:16:00+0000\troute-2\tstart\tx\n")
        c = self.classes(self.run_tick(FakeHub([task(1), task(2)])))
        self.assertEqual(c, {"card:1": "match", "card:2": "extra"})

    def test_board_priorities_order_picks_and_null_does_not_crash(self):
        ids, _ = bt.would_start([task(1, priority=None), task(2, priority="P3"), task(3, priority="P0")])
        self.assertEqual(ids, [3, 2, 1])
        ids, _ = bt.would_start([task(1, priority="P3"), task(2, priority="P3")],
                                lambda tid: [{"type": "board.update", "body": {"priority": "P0"}}] if tid == "t2" else [])
        self.assertEqual(ids, [2, 1])

    def test_repeat_tick_adds_no_duplicates(self):
        self.switch("shadow")
        self.heartbeat([1])
        hub = FakeHub([task(1, labels=["blocked"]), task(2)])
        self.run_tick(hub)
        n = len(hub.by_key)
        self.run_tick(hub)
        self.assertEqual(n, 2)
        self.assertEqual(len(hub.by_key), n)
        self.assertIn("shadow-builds-1000-1", hub.by_key)

    def test_never_starts_a_run_or_writes_elsewhere(self):
        self.switch("shadow")
        hub = FakeHub([task(1), task(2)])
        real = subprocess.Popen

        def boom(*a, **k):
            raise AssertionError("tick started a process")
        subprocess.Popen = boom
        try:
            self.run_tick(hub)
        finally:
            subprocess.Popen = real
        self.assertEqual(set(hub.writes), {"/journal"})
        self.assertEqual(sorted(os.listdir(self.d)), ["hb.json", "state"])

    def test_no_heartbeat_does_nothing(self):
        self.switch("shadow")
        os.remove(self.hb)
        hub = FakeHub([task(1)])
        self.assertEqual(self.run_tick(hub), [])
        self.assertEqual(hub.writes, [])


if __name__ == "__main__":
    unittest.main()
