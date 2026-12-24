#!/usr/bin/env python3
"""Tests for the tick state file and time budget (#2692). Fake hub, no sockets."""
import json, os, shutil, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import tick  # noqa: E402


class Hub:
    """Events have ids 1..N; GET /events honours after= and limit=."""

    def __init__(self, now, n=1, due=3600):
        self.now, self.log = now, []
        self.deadlines = [{"id": "d%d" % i, "due_at": due, "state": "pending", "task_id": "t"}
                          for i in range(n)]
        self.events = [{"id": i + 1, "type": "deadline.created", "at": 0,
                        "data": {"deadline_id": "d%d" % i}} for i in range(n)]

    def call(self, method, path, body=None, key=None):
        self.log.append((method, path, key))
        if path == "/time":
            return {"now": self.now}
        if path == "/deadlines":
            return {"deadlines": self.deadlines}
        if path.startswith("/events"):
            q = dict(p.split("=") for p in path.split("?")[1].split("&"))
            evs = [e for e in self.events if e["id"] > int(q["after"])]
            return {"events": evs[:int(q["limit"])]}
        return {}

    def posts(self):
        return [x for x in self.log if x[0] == "POST" and x[1] in ("/messages", "/pain")]

    def event_reads(self):
        return [x[1] for x in self.log if x[1].startswith("/events")]


class Clock:
    """Fake monotonic clock: each read moves 1 s."""

    def __init__(self):
        self.t = 0

    def __call__(self):
        self.t += 1
        return self.t


class StateTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir, True)
        self.file = os.path.join(self.dir, tick.STATE_FILE)

    def test_no_file_reads_all_and_writes_file(self):
        h = Hub(100, n=3)
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(h.event_reads(), ["/events?after=0&limit=1000"])
        st = json.load(open(self.file))
        self.assertEqual(st["after"], 3)
        self.assertEqual(sorted(st["created"]), ["d0", "d1", "d2"])

    def test_bad_file_reads_all(self):
        open(self.file, "w").write("{not json")
        h = Hub(100, n=2)
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(h.event_reads(), ["/events?after=0&limit=1000"])
        self.assertEqual(json.load(open(self.file))["after"], 2)

    def test_saved_file_reads_only_newer_events(self):
        h = Hub(100, n=3)
        json.dump({"after": 2, "created": {"d0": 0, "d1": 0}, "sent": {}}, open(self.file, "w"))
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(h.event_reads(), ["/events?after=2&limit=1000"])
        self.assertEqual(sorted(json.load(open(self.file))["created"]), ["d0", "d1", "d2"])

    def test_missing_start_in_file_rereads_all_once(self):
        h = Hub(100, n=2)
        json.dump({"after": 9, "created": {"d0": 0}, "sent": {}}, open(self.file, "w"))
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(h.event_reads(), ["/events?after=9&limit=1000", "/events?after=0&limit=1000"])
        self.assertEqual(h.posts(), [])

    def test_500_crossed_100_then_next_tick_posts_nothing(self):
        h = Hub(3600, n=500)
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(len(h.posts()), 2000)  # 50, 80, 100 and the pain, each
        h.log = []
        r = tick.tick(h, state_dir=self.dir)
        self.assertEqual(h.posts(), [])
        self.assertEqual(len(r["crossed"]), 1500)
        print("hub calls, 500 deadlines at 100%%: first tick %d, next tick %d"
              % (2000 + 4, len(h.log)), file=sys.stderr)

    def test_new_threshold_sent_once(self):
        h = Hub(3600, n=1)
        tick.tick(h, state_dir=self.dir)
        h.now, h.log = 7200, []
        tick.tick(h, state_dir=self.dir)
        self.assertEqual([x[2] for x in h.posts()], ["deadline-d0-200"])
        h.log = []
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(h.posts(), [])

    def test_done_deadlines_dropped_from_file(self):
        h = Hub(3600, n=2)
        tick.tick(h, state_dir=self.dir)
        h.deadlines = h.deadlines[1:]
        tick.tick(h, state_dir=self.dir)
        st = json.load(open(self.file))
        self.assertEqual(list(st["sent"]), ["d1"])
        self.assertEqual(list(st["created"]), ["d1"])

    def test_tiny_budget_stops_and_next_tick_sends_rest(self):
        h = Hub(1800, n=10)  # one 50% message each
        r = tick.tick(h, state_dir=self.dir, budget=4, clock=Clock())
        first = len(h.posts())
        self.assertTrue(0 < first < 10, first)
        self.assertEqual(r["left"], 10 - first)
        h.log = []
        r = tick.tick(h, state_dir=self.dir, budget=1000, clock=Clock())
        self.assertEqual(len(h.posts()), 10 - first)
        self.assertEqual(r["left"], 0)

    def test_hub_error_mid_tick_keeps_what_was_sent(self):
        h = Hub(1800, n=3)
        real = h.call

        def flaky(method, path, body=None, key=None):
            if key == "deadline-d1-50":
                raise tick.HubError("boom")
            return real(method, path, body, key)
        h.call = flaky
        self.assertEqual(tick.tick(h, state_dir=self.dir)["hub"], "down")
        h.call, h.log = real, []
        tick.tick(h, state_dir=self.dir)
        self.assertEqual(sorted(x[2] for x in h.posts()), ["deadline-d1-50", "deadline-d2-50"])

    def test_no_state_dir_keeps_old_behaviour(self):
        h = Hub(3600, n=1)
        tick.tick(h)
        tick.tick(h)
        self.assertEqual(len(h.posts()), 8)


if __name__ == "__main__":
    unittest.main()
