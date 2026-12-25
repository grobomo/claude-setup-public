#!/usr/bin/env python3
"""Tests for modules/restore/ship-backup (#1834, plan rebuild-phase-7 step 1b).

Round trip over a directory transport (SHIP_SEND_CMD = receive-backup with
RECEIVE_DIR set), timeout and detach rules, and a fake tick that must not fail.
"""
import hashlib, os, sqlite3, subprocess, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SB = os.path.join(ROOT, "modules", "restore", "ship-backup")
RB = os.path.join(ROOT, "modules", "restore", "receive-backup")


def make_hub_db(path, events=4):
    c = sqlite3.connect(path)
    c.execute("PRAGMA journal_mode=WAL")
    c.execute("CREATE TABLE schema_version (version INTEGER PRIMARY KEY)")
    c.execute("INSERT INTO schema_version VALUES (3)")
    c.execute("CREATE TABLE event (id INTEGER PRIMARY KEY, body TEXT)")
    c.executemany("INSERT INTO event VALUES (?, ?)", [(i, "e%d" % i) for i in range(1, events + 1)])
    c.commit()
    return c  # left open: the newest commits sit in the -wal file


class Base(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.t = t.name
        self.db = os.path.join(self.t, "hub.db")
        self.conn = make_hub_db(self.db)
        self.addCleanup(self.conn.close)
        self.recv = os.path.join(self.t, "backups")
        self.ship = os.path.join(self.t, "ship")
        self.clock = os.path.join(self.t, "clock")
        with open(self.clock, "w") as f:
            f.write("1700000000\n")
        self.env = dict(os.environ, HUB_DB=self.db, SHIP_DIR=self.ship, SHIP_CLOCK_FILE=self.clock,
                        RECEIVE_DIR=self.recv, DEADMAN_DIR=os.path.join(self.t, "dm"),
                        RECEIVE_CLOCK_FILE=self.clock, SHIP_SEND_CMD=RB, PYTHONPATH="",
                        RECEIVE_FAKE_DISK_PCT="1")
        for k in ("SHIP_TIMEOUT", "HUB_CLOCK_FILE"):
            self.env.pop(k, None)

    def run_sb(self, *args, timeout=30, **env):
        return subprocess.run([SB, *args], env=dict(self.env, **env), capture_output=True,
                              text=True, timeout=timeout)

    def wait_log(self, n):
        """Wait until ship.log has n lines: detached children are done, nothing writes after cleanup."""
        log = os.path.join(self.ship, "ship.log")
        for _ in range(100):
            if os.path.exists(log):
                with open(log) as f:
                    if len(f.read().splitlines()) >= n:
                        return
            time.sleep(0.1)
        self.fail("ship.log never reached %d lines" % n)

    def script(self, body):
        p = os.path.join(self.t, "send.sh")
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, 0o755)
        return p


class RoundTrip(Base):
    def test_verified_copy(self):
        r = self.run_sb()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("hub-1700000000 last_event_id=4", r.stdout)
        got = os.path.join(self.recv, "hub-1700000000.db")
        c = sqlite3.connect(got)  # includes rows that only live in the -wal
        self.assertEqual(c.execute("SELECT MAX(id) FROM event").fetchone()[0], 4)
        c.close()
        self.assertTrue(os.path.exists(os.path.join(self.t, "dm", "backup-ok")))
        self.assertIn("ship-ok", open(os.path.join(self.ship, "ship.log")).read())
        self.assertIn("receive-ok", open(os.path.join(self.recv, "receive.log")).read())

    def test_manifest_matches_copy(self):
        self.run_sb()
        import json
        man = json.load(open(os.path.join(self.recv, "hub-1700000000.json")))
        data = open(os.path.join(self.recv, "hub-1700000000.db"), "rb").read()
        self.assertEqual(man["sha256"], hashlib.sha256(data).hexdigest())
        self.assertEqual((man["size"], man["last_event_id"], man["schema_version"], man["hub_time"]),
                         (len(data), 4, 3, 1700000000))

    def test_source_db_untouched_and_no_work_files(self):
        self.run_sb()
        self.assertEqual(sqlite3.connect(self.db).execute("SELECT COUNT(*) FROM event").fetchone()[0], 4)
        self.assertEqual([n for n in os.listdir(self.ship) if n.startswith(".work-")], [])


class Failures(Base):
    def test_receiver_refusal_exits_1_with_one_line(self):
        r = self.run_sb()  # first ship stores hub-1700000000
        r = self.run_sb()  # same tick again: the receiver refuses (name exists)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1, r.stderr)
        self.assertIn("ship-failed", open(os.path.join(self.ship, "ship.log")).read())

    def test_missing_db_and_missing_env(self):
        r = self.run_sb(HUB_DB=os.path.join(self.t, "nope.db"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("no such database", r.stderr)
        e = dict(self.env)
        e.pop("HUB_DB")
        r = subprocess.run([SB], env=e, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 1)

    def test_send_command_missing(self):
        r = self.run_sb(SHIP_SEND_CMD="/nonexistent/cmd")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(len(r.stderr.strip().splitlines()), 1)

    def test_send_exit_nonzero(self):
        r = self.run_sb(SHIP_SEND_CMD=self.script("cat >/dev/null; echo boom; exit 7"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("exit 7", r.stderr)
        self.assertIn("boom", r.stderr)

    def test_failure_text_is_first_stderr_line(self):
        r = self.run_sb(SHIP_SEND_CMD=self.script(
            "cat >/dev/null; echo first-line >&2; echo second-line >&2; exit 255"))
        self.assertIn("first-line", r.stderr)
        self.assertNotIn("second-line", r.stderr)

    def test_known_hosts_options_reach_send_cmd(self):
        out = os.path.join(self.t, "args")
        kh = os.path.join(self.t, "kh")
        r = self.run_sb(SHIP_KNOWN_HOSTS=kh, SHIP_SEND_CMD=self.script(
            'cat >/dev/null; echo "$@" > %s' % out))
        self.assertEqual(r.returncode, 0, r.stderr)
        a = open(out).read()
        self.assertIn("-o UserKnownHostsFile=" + kh, a)
        self.assertIn("-o StrictHostKeyChecking=yes", a)

    def test_no_known_hosts_no_options(self):
        out = os.path.join(self.t, "args")
        self.run_sb(SHIP_SEND_CMD=self.script('cat >/dev/null; echo "[$@]" > %s' % out))
        self.assertEqual(open(out).read().strip(), "[]")

    def test_default_ssh_gets_options_before_host(self):
        out = os.path.join(self.t, "args")
        bindir = os.path.join(self.t, "bin")
        os.makedirs(bindir)
        with open(os.path.join(bindir, "ssh"), "w") as f:
            f.write('#!/bin/sh\ncat >/dev/null\necho "$@" > %s\n' % out)
        os.chmod(os.path.join(bindir, "ssh"), 0o755)
        env = dict(self.env, PATH=bindir + ":" + os.environ["PATH"], VPS_HOST="203.0.113.5",
                   SHIP_KNOWN_HOSTS="/x/kh")
        env.pop("SHIP_SEND_CMD", None)
        r = subprocess.run([SB], env=env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        a = open(out).read().strip()
        self.assertTrue(a.endswith("-o StrictHostKeyChecking=yes 203.0.113.5"), a)
        self.assertIn("-o UserKnownHostsFile=/x/kh", a)


class Timeout(Base):
    def test_hung_send_is_killed_at_timeout(self):
        # the sleep is a grandchild: the whole process group must die, or pipes stay open
        s = self.script("sleep 30 & cat >/dev/null; wait")
        t0 = time.time()
        r = self.run_sb(SHIP_SEND_CMD=s, SHIP_TIMEOUT="1", timeout=15)
        self.assertLess(time.time() - t0, 10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("timed out", r.stderr)

    def test_default_timeout_is_120(self):
        src = open(SB).read()
        self.assertIn("DEFAULT_TIMEOUT = 120", src)


class Detach(Base):
    def test_returns_at_once_and_ships_later(self):
        s = self.script("sleep 2; exec " + RB)
        t0 = time.time()
        r = self.run_sb("--detach", SHIP_SEND_CMD=s)
        self.assertEqual(r.returncode, 0)
        self.assertLess(time.time() - t0, 1.5)
        self.assertFalse(os.path.exists(os.path.join(self.recv, "hub-1700000000.db")))
        for _ in range(100):
            if os.path.exists(os.path.join(self.recv, "hub-1700000000.json")):
                break
            time.sleep(0.1)
        self.assertTrue(os.path.exists(os.path.join(self.recv, "hub-1700000000.db")))
        self.wait_log(1)

    def test_detached_child_is_in_its_own_session(self):
        s = self.script("ps -o sid= -p $PPID > %s; cat >/dev/null" %
                        os.path.join(self.t, "sid"))
        self.run_sb("--detach", SHIP_SEND_CMD=s)
        for _ in range(100):
            if os.path.exists(os.path.join(self.t, "sid")) and open(os.path.join(self.t, "sid")).read().strip():
                break
            time.sleep(0.1)
        child_sid = int(open(os.path.join(self.t, "sid")).read())
        self.assertNotEqual(child_sid, os.getsid(0))
        self.wait_log(1)

    def test_failed_ship_never_fails_a_fake_tick(self):
        tick = os.path.join(self.t, "tick.sh")
        with open(tick, "w") as f:
            f.write("#!/bin/sh\nset -e\n%s --detach\necho tick-done > %s\n" %
                    (SB, os.path.join(self.t, "tick-out")))
        os.chmod(tick, 0o755)
        for bad in ("/nonexistent/cmd", self.script("exit 9")):
            r = subprocess.run([tick], env=dict(self.env, SHIP_SEND_CMD=bad), capture_output=True,
                               timeout=30)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertTrue(os.path.exists(os.path.join(self.t, "tick-out")))
            os.unlink(os.path.join(self.t, "tick-out"))
        r = subprocess.run([tick], env=dict(self.env, HUB_DB="/nonexistent.db"), capture_output=True,
                           timeout=30)
        self.assertEqual(r.returncode, 0)
        self.wait_log(3)
        with open(os.path.join(self.ship, "ship.log")) as f:
            self.assertEqual(f.read().count("ship-failed"), 3)

    def test_detach_with_unwritable_state_dir_still_returns_0(self):
        r = self.run_sb("--detach", SHIP_DIR="/proc/nope/ship")
        self.assertEqual(r.returncode, 0)


if __name__ == "__main__":
    unittest.main()
