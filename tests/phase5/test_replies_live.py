"""Tests for modules/phase5/replies_live.py (#1872).
Run: python3 -I tests/phase5/test_replies_live.py
Env REPLIES_LIVE_PATH points at a mutant copy (tools/run-mutation)."""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
os.environ["HUB_AGENT_TOKEN"] = "replies-live"  # test-mode hub: the token names the agent (#2649)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
P = os.environ.get("REPLIES_LIVE_PATH", os.path.join(ROOT, "modules", "phase5", "replies_live.py"))
spec = importlib.util.spec_from_file_location("replies_live", P)
rl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rl)

COMMENT = {"id": 4711, "repo": "o/r", "number": 5, "text": "hello"}
NOW = 1000000


class FakeHub:
    """Same post() as HubClient; keeps tasks by Idempotency-Key."""
    def __init__(self):
        self.tasks, self.keys, self.deadlines = [], {}, []

    def post(self, path, body, key=None):
        if key in self.keys:
            return 200, self.keys[key]
        if path == "/tasks":
            r = dict(body, id="t%d" % (len(self.tasks) + 1), state="ready", created_at=NOW)
            self.tasks.append(r)
        else:
            r = dict(body, id="d%d" % (len(self.deadlines) + 1))
            self.deadlines.append(r)
        self.keys[key] = r
        return 201, r


class Replies(unittest.TestCase):
    def test_one_task_and_replay_none_new(self):
        hub = FakeHub()
        a = rl.reply_task(hub, COMMENT, NOW)
        b = rl.reply_task(hub, COMMENT, NOW + 5)
        self.assertEqual(a["id"], b["id"])
        self.assertEqual((len(hub.tasks), len(hub.deadlines)), (1, 1))
        self.assertEqual(hub.tasks[0]["payload"]["due_at"], NOW + 30 * 60)
        self.assertEqual(hub.tasks[0]["payload"]["start_by"], NOW + 10 * 60)

    def test_two_comments_two_tasks(self):
        hub = FakeHub()
        rl.reply_task(hub, COMMENT, NOW)
        rl.reply_task(hub, dict(COMMENT, id=4712), NOW)
        self.assertEqual(len(hub.tasks), 2)

    def test_real_stub_replay(self):
        d = tempfile.mkdtemp()
        sock = os.path.join(d, "h.sock")
        p = subprocess.Popen([sys.executable, "-I", os.path.join(ROOT, "modules", "hub", "stub", "hub-stub.py"),
                              "--socket", sock, "--test-mode"], stderr=subprocess.DEVNULL)
        try:
            for _ in range(100):
                if os.path.exists(sock):
                    break
                time.sleep(0.05)
            hub = rl.HubClient(sock)
            a = rl.reply_task(hub, COMMENT, NOW)
            b = rl.reply_task(hub, COMMENT, NOW)
            self.assertEqual(a["id"], b["id"])
        finally:
            p.terminate()
            p.wait()
            shutil.rmtree(d)


class Switch(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.out = os.path.join(self.d, "outbox")
        self.posted = []

    def tearDown(self):
        shutil.rmtree(self.d)

    def word(self, w):
        os.makedirs(os.path.join(self.d, "cutover"), exist_ok=True)
        with open(os.path.join(self.d, "cutover", "replies"), "w") as f:
            f.write(w + "\n")

    def send(self):
        return rl.send_reply(self.out, "t1", "say", "hi", self.posted.append,
                             lambda b: False, state=self.d)

    def test_old_shadow_missing_write_nothing(self):
        for w in (None, "old", "shadow"):
            if w:
                self.word(w)
            self.assertEqual(self.send(), "skipped")
            self.assertFalse(os.path.exists(self.out))
            self.assertEqual(self.posted, [])

    def test_new_writes_once(self):
        self.word("new")
        self.assertEqual(self.send(), "posted")
        self.assertEqual(self.send(), "already")
        self.assertEqual(len(self.posted), 1)
        self.assertTrue(os.path.isdir(self.out))

    def test_switch_back_is_read_at_write_time(self):
        self.word("new")
        self.assertEqual(self.send(), "posted")
        self.word("old")
        self.assertEqual(rl.send_reply(self.out, "t2", "say", "x", self.posted.append,
                                       lambda b: False, state=self.d), "skipped")
        self.assertEqual(len(self.posted), 1)


class Reports(unittest.TestCase):
    def test_every_report_maps_to_a_script_or_timer(self):
        reps = rl.load_reports()
        self.assertTrue(reps)
        names = [r["name"] for r in reps]
        self.assertEqual(len(names), len(set(names)))
        for r in reps:
            self.assertIn(r["kind"], ("code", "llm"))
            self.assertTrue(r.get("ref") or r.get("timer"), r["name"])
            if r.get("ref"):
                self.assertTrue(os.path.isfile(os.path.join(ROOT, r["ref"])), r["ref"])
            if r.get("timer"):
                found = subprocess.run(["find", os.path.join(ROOT, "modules"), "-name", r["timer"]],
                                       capture_output=True, text=True).stdout.strip()
                self.assertTrue(found, r["timer"])

    def test_every_report_script_is_listed(self):
        listed = {r.get("ref") for r in rl.load_reports()}
        for n in os.listdir(os.path.join(ROOT, "tools")):
            if n.startswith("report-"):
                self.assertIn("tools/" + n, listed)

    def test_one_task_per_report_replay_none_new(self):
        hub = FakeHub()
        a = rl.report_tasks(hub, NOW)
        n = len(hub.tasks)
        self.assertEqual(n, len(rl.load_reports()))
        rl.report_tasks(hub, NOW + 60)
        self.assertEqual(len(hub.tasks), n)
        self.assertEqual(len(a), n)


if __name__ == "__main__":
    unittest.main()
