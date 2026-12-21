#!/usr/bin/env python3
"""Unit tests for modules/clock/mirror.py (#1768, plan rebuild-phase-2 E3). Fake hub, no real time."""
import json, os, sys, tempfile, threading, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import mirror, tick  # noqa: E402


class FakeHub:
    def __init__(self, now, down=False, cases=()):
        self.now, self.down, self.cases = now, down, list(cases)

    def call(self, method, path, body=None, key=None):
        if self.down:
            raise tick.HubError("down")
        p = path.split("?")[0]
        if p == "/time":
            return {"now": self.now}
        if p == "/cases":
            return {"cases": self.cases}
        if p == "/tasks":
            return {"tasks": [{"id": "t1", "state": "running"}, {"id": "t2", "state": "done"}]}
        if p == "/journal":
            return {"entries": [{"id": "j%d" % i, "type": "tick"} for i in range(30)]}
        if p == "/messages":
            return {"messages": [{"id": "m1", "to": "user"}]}
        return {}


class MirrorTest(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.d.name, "mirror.json")

    def tearDown(self):
        self.d.cleanup()

    def run_tick(self, hub):
        return tick.tick(hub, mirror=mirror.make_mirror(hub, self.path))

    def load(self):
        with open(self.path) as f:
            return json.load(f)

    def test_written_at_moves_900_seconds(self):
        self.run_tick(FakeHub(1700000000))
        a = self.load()["written_at"]
        self.run_tick(FakeHub(1700000900))
        doc = self.load()
        self.assertEqual(doc["written_at"] - a, 900)
        self.assertEqual(doc["written_at_iso"], "2023-11-14T22:28:20Z")
        self.assertEqual(doc["hub"], "up")

    def test_body(self):
        self.run_tick(FakeHub(1700000000, cases=[{"id": "c1", "state": "open"}, {"id": "c2", "state": "closed"}]))
        doc = self.load()
        self.assertEqual([c["id"] for c in doc["open_cases"]], ["c1"])
        self.assertEqual([t["id"] for t in doc["running_tasks"]], ["t1"])
        self.assertEqual(len(doc["newest_journal"]), mirror.NEWEST)
        self.assertEqual(doc["newest_journal"][-1]["id"], "j29")
        self.assertEqual(len(doc["waiting_user"]), 1)

    def test_hub_down_keeps_body(self):
        self.run_tick(FakeHub(1700000000, cases=[{"id": "c1", "state": "open"}]))
        before = self.load()
        res = self.run_tick(FakeHub(1700000900, down=True))
        after = self.load()
        self.assertEqual(res["hub"], "down")
        self.assertEqual(after["hub"], "down")
        self.assertEqual(after["open_cases"], before["open_cases"])
        self.assertEqual(after["written_at"], before["written_at"])  # stale, and a reader can see it
        self.assertIn("written_at_attempt", after)

    def test_hub_down_first_ever(self):
        self.run_tick(FakeHub(1700000000, down=True))
        doc = self.load()
        self.assertEqual(doc["hub"], "down")
        self.assertNotIn("written_at", doc)

    def test_recovery_clears_attempt(self):
        self.run_tick(FakeHub(1700000000, down=True))
        self.run_tick(FakeHub(1700000900))
        doc = self.load()
        self.assertEqual(doc["hub"], "up")
        self.assertNotIn("written_at_attempt", doc)

    def test_unwritable_dir_reported_not_raised(self):
        hub = FakeHub(1700000000)
        res = tick.tick(hub, mirror=mirror.make_mirror(hub, os.path.join(self.d.name, "no", "such", "m.json")))
        self.assertIn("mirror_error", res)

    def test_reader_never_sees_half_a_file(self):
        self.run_tick(FakeHub(1700000000))
        stop, bad, reads = threading.Event(), [], [0]

        def reader():
            while not stop.is_set():
                try:
                    json.load(open(self.path))
                    reads[0] += 1
                except (ValueError, OSError) as e:
                    bad.append(repr(e))

        th = threading.Thread(target=reader)
        th.start()
        big = [{"id": "c%d" % i, "state": "open", "pad": "x" * 200} for i in range(300)]
        for i in range(150):
            self.run_tick(FakeHub(1700000000 + 900 * i, cases=big))
        stop.set()
        th.join()
        self.assertEqual(bad, [])
        self.assertGreater(reads[0], 0)
        self.assertEqual([f for f in os.listdir(self.d.name) if f.endswith(".tmp")], [])


if __name__ == "__main__":
    unittest.main()
