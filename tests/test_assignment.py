"""Tests for tools/assignment.py (#1556).
Run: python3 -I tests/test_assignment.py
"""
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import assignment as a  # noqa: E402

SCHEMA = ("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER,"
          " pid INTEGER, state TEXT, pr TEXT, st INTEGER DEFAULT 0, miss INTEGER DEFAULT 0);"
          "CREATE TABLE waits(pr TEXT PRIMARY KEY, since INTEGER);")


class Base(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.p = os.path.join(self.d.name, "routes.db")
        self.env = {k: os.environ.get(k) for k in ("STATE_DIR", "ROUTE_DB", "ROUTE_HEARTBEAT")}
        os.environ["STATE_DIR"] = self.d.name
        c = sqlite3.connect(self.p)
        c.executescript(SCHEMA)
        c.commit()
        c.close()

    def tearDown(self):
        for k, v in self.env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        self.d.cleanup()

    def put(self, routes=(), waits=()):
        c = sqlite3.connect(self.p)
        c.executemany("INSERT INTO routes(card,worker,started,pid,st,state,pr)"
                      " VALUES(?,?,?,?,?,?,?)", routes)
        c.executemany("INSERT INTO waits VALUES(?,?)", waits)
        c.commit()
        c.close()

    def state(self, w="w1", hb=None, **kw):
        return a.worker_state(w, a.connect(self.p), hb=hb or {}, now=1000, **kw)


class Table(Base):
    def test_working(self):
        self.put([(1, "w1", 5, 100, 7, "running", None)])
        self.assertEqual(self.state(alive=lambda p, s: (p, s) == (100, 7)), "working")

    def test_start_pending_pid0_is_working(self):
        self.put([(1, "w1", 5, 0, 0, "running", None)])
        self.assertEqual(self.state(alive=lambda p, s: False), "working")

    def test_orphan(self):
        self.put([(1, "w1", 5, 100, 7, "running", None)])
        self.assertEqual(self.state(alive=lambda p, s: False), "orphan")

    def test_remote_down_is_unknown_not_stopped(self):
        self.put([(1, "w1", 5, 100, 7, "running", None)])
        for up in (lambda h: None, lambda h: False):
            s = self.state(hosts={"w1": "h"}, host_up=up, alive=lambda p, s: False)
            self.assertEqual(s, "unknown")

    def test_remote_up_checks_pid(self):
        self.put([(1, "w1", 5, 100, 7, "running", None)])
        self.assertEqual(self.state(hosts={"w1": "h"}, host_up=lambda h: True,
                                    alive=lambda p, s: True), "working")

    def test_review_waiting_ci_and_review(self):
        self.put([(1, "w1", 5, 0, 0, "review", "pr1")])
        self.assertEqual(self.state(), "waiting-ci")
        self.put(waits=[("pr1", 900)])
        self.assertEqual(self.state(), "waiting-review")

    def test_running_row_wins_over_review(self):
        self.put([(1, "w1", 5, 0, 0, "review", "pr1"), (2, "w1", 6, 100, 7, "running", "pr1")])
        self.assertEqual(self.state(alive=lambda p, s: True), "working")
        self.assertEqual(self.state(alive=lambda p, s: False), "orphan")

    def test_no_row_heartbeat_map(self):
        for hb, want in [("no-cards", "no-startable-card"), ("p0-standby", "no-startable-card"),
                         ("error", "error"), ("stop-all", "stopped"), ("limits", "stopped"),
                         ("busy", "unknown"), ("", "unknown")]:
            self.assertEqual(self.state(hb={"w1": hb}), want, hb)
        self.assertEqual(self.state(hb={}), "unknown")

    def test_paused_by_limit_file(self):
        os.makedirs(os.path.join(self.d.name, "LIMIT-ONE"))
        lf = os.path.join(self.d.name, "LIMIT-ONE", "w1")
        with open(lf, "w") as f:
            f.write("2000")
        self.assertEqual(self.state(hb={"w1": "no-cards"}), "paused")
        with open(lf, "w") as f:
            f.write("500")  # reset passed
        self.assertEqual(self.state(hb={"w1": "no-cards"}), "no-startable-card")

    def test_every_state_is_reachable(self):
        self.assertEqual(len(a.STATES), 9)

    def test_read_only(self):
        c = a.connect(self.p)
        with self.assertRaises(sqlite3.OperationalError):
            c.execute("INSERT INTO waits VALUES('x', 1)")

    def test_missing_db(self):
        with self.assertRaises(sqlite3.OperationalError):
            a.connect(os.path.join(self.d.name, "nope.db"))
        self.assertFalse(os.path.exists(os.path.join(self.d.name, "nope.db")))

    def test_line_fits_38(self):
        r = ("claude-long-name", 12345, "no-startable-card", 0)
        self.assertLessEqual(len(a.line(r, 99999)), 38)
        self.assertEqual(a.line(("w1", 7, "working", 1000), 1000 + 125 * 60), "w1 #7 working 2h")
        self.assertEqual(a.line(("w1", None, "stopped", None), 5), "w1 - stopped")


class Replay(Base):
    def test_replay(self):
        with open(os.path.join(HERE, "fixtures", "assignment-replay.json")) as f:
            ticks = json.load(f)["ticks"]
        for i, t in enumerate(ticks):
            c = sqlite3.connect(self.p)
            c.execute("DELETE FROM routes")
            c.execute("DELETE FROM waits")
            c.commit()
            c.close()
            self.put([(card, w, s, pid, st, state, pr)
                      for w, card, s, pid, st, state, pr in t["routes"]],
                     [tuple(x) for x in t["waits"]])
            live = {tuple(x) for x in t["alive"]}
            rows = a.assignment(a.connect(self.p), alive=lambda p, s: (p, s) in live,
                                hb=t["heartbeat"], now=t["now"])
            got = {w: s for w, _c, s, _t in rows}
            self.assertEqual(got, t["want"], "tick %d: %s" % (i, t["router"]))


class Cli(Base):
    def test_cli_prints_lines_and_does_not_write(self):
        self.put([(1, "w1", 5, 0, 0, "review", "pr1")])
        with open(os.path.join(self.d.name, "router-heartbeat.json"), "w") as f:
            json.dump({"workers": {"w2": {"state": "no-cards"}}}, f)
        before = os.stat(self.p).st_mtime_ns
        env = dict(os.environ, ROUTE_DB=self.p)
        r = subprocess.run([os.path.join(HERE, "..", "tools", "assignment")],
                           env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        lines = r.stdout.splitlines()
        self.assertEqual(len(lines), 2)
        self.assertTrue(lines[0].startswith("w1 #1 waiting-ci"))
        self.assertTrue(lines[1].startswith("w2 - no-startable-card"))
        self.assertTrue(all(len(x) <= 38 for x in lines))
        self.assertEqual(os.stat(self.p).st_mtime_ns, before)


if __name__ == "__main__":
    unittest.main()
