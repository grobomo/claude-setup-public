#!/usr/bin/env python3
"""Tests for modules/restore/takeback and receive-backup-main (#1845).

Fake hub databases (modules/hub/store.py), fake service commands that append
to a log, and receive-backup-main as the real send target.
"""
import json, os, shutil, sqlite3, subprocess, sys, tempfile, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
TB = os.path.join(ROOT, "modules", "restore", "takeback")
RBM = os.path.join(ROOT, "modules", "restore", "receive-backup-main")
sys.path.insert(0, os.path.join(ROOT, "modules", "hub"))
import store as S  # noqa: E402


class Clock:
    def now(self):
        return 1000


def make_db(path, n):
    st = S.Store(path, Clock())
    for i in range(n):
        st.write("journal.test", "w", lambda c, i=i: (None, {"n": i}))
    st.w.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    st.w.close()


def last_id(path):
    c = sqlite3.connect(path)
    try:
        return c.execute("SELECT COALESCE(MAX(id),0) FROM event").fetchone()[0]
    finally:
        c.close()


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        r = self.t.name
        self.dir, self.inbox = r + "/tb", r + "/inbox"
        self.vps, self.main = r + "/vps.db", r + "/main.db"
        self.log, self.fail = r + "/log", r + "/fail"
        fake = r + "/fake"
        with open(fake, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> %s\n[ -e %s ] && [ "$1" = "$FAILON" ] && exit 1\nexit 0\n' % (self.log, self.fail))
        os.chmod(fake, 0o755)
        e = {k: v for k, v in os.environ.items() if not k.startswith(("TAKEBACK_", "SHIP_", "RECEIVE_"))}
        e.update(TAKEBACK_DIR=self.dir, TAKEBACK_INBOX=self.inbox, HUB_DB=self.vps, MAIN_HUB_DB=self.main,
                 TAKEBACK_STOP_CLOCK_CMD=fake + " clock-stop", TAKEBACK_STOP_HUB_CMD=fake + " hub-stop",
                 TAKEBACK_MAIN_STOP_CMD=fake + " main-stop", TAKEBACK_MAIN_START_CMD=fake + " main-start",
                 TAKEBACK_START_CLOCK_CMD=fake + " clock-start", TAKEBACK_PING_CMD=fake + " ping repair-ok",
                 TAKEBACK_SEND_CMD=RBM, RECEIVE_FAKE_DISK_PCT="10", FAILON="")
        self.e = e

    def go(self, *a, **env):
        return subprocess.run([sys.executable, "-I", TB] + list(a), env=dict(self.e, **env),
                              capture_output=True, text=True, timeout=120)

    def lines(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log) as f:
            return f.read().split("\n")[:-1]

    def scenario(self, vps_events, main_events):
        make_db(self.vps, vps_events)
        make_db(self.main, main_events)

    def state(self):
        with open(self.dir + "/takeback.state") as f:
            return json.load(f)

    def put_state(self, st):
        with open(self.dir + "/takeback.state", "w") as f:
            json.dump(st, f)

    def test_refuses_without_go(self):
        self.scenario(5, 3)
        r = self.go("all", "--shipped-id", "3")
        self.assertEqual(r.returncode, 1)
        self.assertIn("--go", r.stderr)
        self.assertEqual(self.lines(), [])
        self.assertFalse(os.path.exists(self.dir + "/takeback.state"))

    def test_clean_path(self):
        self.scenario(5, 3)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("path: ship", r.stdout)
        self.assertEqual(self.lines(), ["clock-stop", "hub-stop", "main-stop", "main-start", "clock-start", "ping repair-ok"])
        self.assertEqual(last_id(self.main), 5)  # the VPS copy is now main's db
        self.assertEqual(self.state()["done"], ["freeze", "ship", "restore", "compare", "resume"])

    def test_old_db_is_kept(self):
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        old = self.main + ".pre-takeback"
        self.assertTrue(os.path.isfile(old))
        self.assertEqual(last_id(old), 3)

    def test_diverged_writes_report_and_does_not_merge(self):
        self.scenario(5, 4)  # main wrote event 4 after the shipped id 3
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 4, r.stderr)
        self.assertIn("diverged", r.stderr)
        with open(self.dir + "/takeback-diverged.txt") as f:
            rep = f.read()
        self.assertIn("Nothing merged", rep)
        self.assertEqual(last_id(self.main + ".pre-takeback"), 4)
        self.assertEqual(last_id(self.main), 5)  # the copy, not a merge of the two
        self.assertNotIn("clock-start", self.lines())  # no resume
        self.assertNotIn("ping repair-ok", self.lines())
        self.assertNotIn("resume", self.state()["done"])

    def test_skip_path_when_nothing_new(self):
        self.scenario(3, 3)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("path: skip", r.stdout)
        self.assertIn("skipped", r.stdout)
        self.assertFalse(os.path.exists(self.main + ".pre-takeback"))
        self.assertNotIn("main-stop", self.lines())
        self.assertEqual(self.lines()[-3:], ["main-start", "clock-start", "ping repair-ok"])

    def end_state(self):
        return (last_id(self.main), last_id(self.main + ".pre-takeback"), self.state()["done"])

    def test_rerun_after_failure_gives_same_end_state(self):
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        want = self.end_state()
        self.tearDown_and_redo()
        open(self.fail, "w").close()
        r = self.go("all", "--go", "--shipped-id", "3", FAILON="clock-start")
        self.assertEqual(r.returncode, 2)
        self.assertNotIn("resume", self.state()["done"])
        os.unlink(self.fail)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("step restore already done", r.stdout)
        self.assertEqual(self.end_state(), want)
        self.assertEqual(self.lines().count("ping repair-ok"), 1)  # the failed run never pinged

    def tearDown_and_redo(self):
        for p in (self.dir, self.inbox, self.log, self.main, self.vps, self.main + ".pre-takeback"):
            shutil.rmtree(p, ignore_errors=True) if os.path.isdir(p) else (os.path.exists(p) and os.unlink(p))
        self.scenario(5, 3)

    def test_kill_between_rename_and_copy(self):
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        want = self.end_state()
        st = self.state()
        st["done"] = ["freeze", "ship"]  # as if killed after the rename, before the copy landed
        self.put_state(st)
        os.unlink(self.main)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.end_state(), want)
        self.assertEqual(last_id(self.main + ".pre-takeback"), 3)

    def test_unknown_db_next_to_old_is_not_overwritten(self):
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        st = self.state()
        st["done"] = ["freeze", "ship"]
        self.put_state(st)
        make_db(self.main + ".x", 9)
        os.replace(self.main + ".x", self.main)  # someone wrote a new db with other events
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 2)
        self.assertEqual(last_id(self.main), 9)

    def test_freeze_stops_clock_then_hub_before_backup(self):
        self.scenario(5, 3)
        self.go("vps", "--go", "--shipped-id", "3")
        self.assertEqual(self.lines(), ["clock-stop", "hub-stop"])
        self.assertTrue(os.path.isfile(self.dir + "/last.db"))
        self.assertIn("freeze", self.state()["done"])

    def epoch_env(self, start=2):
        """A wrapper around the real epoch-authority on a temp file; logs each call."""
        r = self.t.name
        ef = r + "/epoch"
        EA = os.path.join(ROOT, "modules", "failover", "epoch-authority")
        subprocess.run([sys.executable, "-I", EA, "init", str(start)], env=dict(os.environ, EPOCH_FILE=ef),
                       check=True, capture_output=True)
        w = r + "/ea"
        with open(w, "w") as f:
            f.write('#!/bin/sh\necho "epoch $@" >> %s\n[ -e %s ] && [ "$1" = "$KILLON" ] && exit 1\n'
                    'EPOCH_FILE=%s exec %s -I %s "$@"\n' % (self.log, self.fail + ".ea", ef, sys.executable, EA))
        os.chmod(w, 0o755)
        self.e.update(TAKEBACK_EPOCH_CMD=w, KILLON="")
        return ef

    def epoch(self, ef):
        with open(ef) as f:
            return int(f.read())

    def test_resume_bumps_epoch_and_fences_vps_copy(self):
        ef = self.epoch_env(2)  # N+1 = 2 is the VPS copy's epoch
        self.scenario(5, 3)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.epoch(ef), 3)  # N+2
        self.assertEqual((self.state()["epoch_vps"], self.state()["epoch_new"]), (2, 3))
        with open(self.dir + "/vps-fenced.txt") as f:
            self.assertIn("epoch 2 is fenced", f.read())
        ln = self.lines()
        self.assertLess(ln.index("epoch bump --from 2"), ln.index("main-start"))

    def test_promote_cmd_gets_both_epochs(self):
        self.epoch_env(2)
        self.e["TAKEBACK_PROMOTE_CMD"] = self.e["TAKEBACK_PING_CMD"].replace("ping repair-ok", "promote")
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        ln = self.lines()
        self.assertIn("promote --from 2 --to 3", ln)
        self.assertLess(ln.index("main-start"), ln.index("promote --from 2 --to 3"))

    def test_rerun_never_bumps_twice(self):
        ef = self.epoch_env(2)
        self.scenario(5, 3)
        open(self.fail, "w").close()  # resume fails after the bump
        r = self.go("all", "--go", "--shipped-id", "3", FAILON="clock-start")
        self.assertEqual(r.returncode, 2)
        self.assertEqual(self.epoch(ef), 3)
        os.unlink(self.fail)
        self.assertEqual(self.go("all", "--go", "--shipped-id", "3").returncode, 0)
        self.assertEqual(self.epoch(ef), 3)
        self.assertEqual(self.lines().count("epoch bump --from 2"), 1)
        self.assertEqual(self.go("all", "--go", "--shipped-id", "3").returncode, 0)
        self.assertEqual(self.epoch(ef), 3)

    def test_kill_after_bump_before_state_saved(self):
        ef = self.epoch_env(2)
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        st = self.state()
        st["done"] = [x for x in st["done"] if x != "resume"]
        del st["epoch_new"]  # the bump happened, the record did not
        self.put_state(st)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.epoch(ef), 3)
        self.assertEqual(self.state()["epoch_new"], 3)

    def test_epoch_moved_by_someone_else_stops(self):
        ef = self.epoch_env(2)
        self.scenario(5, 3)
        self.go("vps", "--go", "--shipped-id", "3")
        st = self.state()
        st["epoch_vps"] = 1  # we saw 1, now the file says 2+: not our bump
        self.put_state(st)
        with open(ef, "w") as f:
            f.write("5\n")
        r = self.go("main", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 2)
        self.assertNotIn("main-start", self.lines())

    def test_diverged_does_not_touch_epoch(self):
        ef = self.epoch_env(2)
        self.scenario(5, 4)
        r = self.go("all", "--go", "--shipped-id", "3")
        self.assertEqual(r.returncode, 4)
        self.assertEqual(self.epoch(ef), 2)
        self.assertFalse(os.path.exists(self.dir + "/vps-fenced.txt"))

    def test_no_epoch_cmd_means_no_epoch_step(self):
        self.scenario(5, 3)
        self.go("all", "--go", "--shipped-id", "3")
        self.assertNotIn("epoch_new", self.state())

    def test_receiver_refuses_a_bad_stream(self):
        r = subprocess.run([sys.executable, "-I", RBM], input=b"junk", env=self.e, capture_output=True)
        self.assertEqual(r.returncode, 1)
        self.assertEqual(os.listdir(self.inbox), [".lock"])


if __name__ == "__main__":
    unittest.main()
