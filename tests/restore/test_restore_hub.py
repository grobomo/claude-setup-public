#!/usr/bin/env python3
"""Tests for modules/restore/restore-hub (#1826, plan rebuild-phase-7 step 3).

Fixture backups are real hub databases (made with modules/hub/store.py),
shaped like receive-backup output: hub-TICK.db + hub-TICK.json.
"""
import hashlib, json, os, shutil, sqlite3, subprocess, sys, tempfile, time, unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RH = os.path.join(ROOT, "modules", "restore", "restore-hub")
sys.path.insert(0, os.path.join(ROOT, "modules", "hub"))
import store as S  # noqa: E402


class Clock:
    def now(self):
        return 1000


def git(repo, *a):
    return subprocess.run(["git", "-C", repo, "-c", "user.name=t", "-c", "user.email=t@example.invalid"] + list(a),
                          capture_output=True, text=True, check=True).stdout.strip()


class Base(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.repo = os.path.join(cls.tmp.name, "clone")  # a small git clone with the real hub code
        os.makedirs(cls.repo + "/modules")
        shutil.copytree(os.path.join(ROOT, "modules", "hub"), cls.repo + "/modules/hub",
                        ignore=shutil.ignore_patterns("__pycache__"))
        git(cls.repo, "init", "-q")
        git(cls.repo, "add", "-A")
        git(cls.repo, "commit", "-qm", "x")
        cls.commit = git(cls.repo, "rev-parse", "HEAD")

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        self.bk = os.path.join(self.t.name, "backups")
        os.makedirs(self.bk)
        self.tmpdir = os.path.join(self.t.name, "tmp")
        os.makedirs(self.tmpdir)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("RESTORE_")}
        self.env.update(RESTORE_BACKUPS=self.bk, RESTORE_REPO=self.repo, TMPDIR=self.tmpdir,
                        RESTORE_STATE_DIR=os.path.join(self.t.name, "state"),
                        RESTORE_MAIN_STATE_DIR=os.path.join(self.t.name, "no-main-state"),
                        RESTORE_MAIN_SOCKET=os.path.join(self.t.name, "no-main.sock"),
                        RESTORE_FAKE_DISK_PCT="10")  # not the host disk (#2102)

    def backup(self, tick, events=4, schema_row=None, manifest=None, commit=None):
        db = os.path.join(self.bk, "hub-%d.db" % tick)
        st = S.Store(db, Clock())
        for i in range(events):
            st.write("journal.test", "w", lambda c, i=i: (None, {"n": i}))
        st.w.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        st.w.execute("PRAGMA journal_mode=DELETE")
        st.w.close()
        if schema_row:
            c = sqlite3.connect(db)
            c.execute("INSERT INTO schema_version(version) VALUES (?)", (schema_row,))
            c.commit()
            c.close()
        with open(db, "rb") as f:
            data = f.read()
        c = sqlite3.connect(db)
        schema = c.execute("SELECT MAX(version) FROM schema_version").fetchone()[0]
        c.close()
        m = {"last_event_id": events, "sha256": hashlib.sha256(data).hexdigest(), "size": len(data),
             "schema_version": schema, "hub_time": int(time.time()) - 60, "commit": commit or self.commit}
        m.update(manifest or {})
        with open(os.path.join(self.bk, "hub-%d.json" % tick), "w") as f:
            json.dump(m, f)
        return db

    def run_rh(self, *args, **env):
        return subprocess.run([sys.executable, "-I", RH] + list(args), env=dict(self.env, **env),
                              capture_output=True, text=True, timeout=120)

    def snapshot(self):
        out = {}
        for n in sorted(os.listdir(self.bk)):
            with open(os.path.join(self.bk, n), "rb") as f:
                out[n] = hashlib.sha256(f.read()).hexdigest()
        return out


class Drill(Base):
    def test_drill_restores_checks_and_cleans_up(self):
        self.backup(1000)
        before = self.snapshot()
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for p in ("select", "code", "copy", "start", "check"):
            self.assertRegex(r.stdout, r"(?m)^phase %s +\d+\.\ds" % p)
        self.assertRegex(r.stdout, r"(?m)^restored event=4 age=\d+$")
        self.assertEqual(self.snapshot(), before, "the receive dir must not change")
        self.assertEqual(os.listdir(self.tmpdir), [], "drill dir removed")

    def test_more_events_than_one_page(self):
        """/events pages at 100 (#2352): the id check must use last_id (#3037)."""
        self.backup(1000, events=150)
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertRegex(r.stdout, r"(?m)^restored event=150 age=\d+$")

    def test_drill_picks_the_newest_usable_copy(self):
        self.backup(1000, events=2)
        self.backup(2000, events=5)
        db = os.path.join(self.bk, "hub-2000.db")
        with open(db, "r+b") as f:  # corrupt the newest copy: sha differs
            f.seek(200)
            f.write(b"\xff\xff\xff\xff")
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("skip hub-2000", r.stdout)
        self.assertIn("restored event=2 ", r.stdout)

    def test_no_backup_exits_2(self):
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)

    def test_all_copies_bad_exits_2(self):
        self.backup(1000, manifest={"sha256": "0" * 64})
        self.assertEqual(self.run_rh("--drill").returncode, 2)

    def test_event_id_mismatch_exits_3(self):
        self.backup(1000, events=4, manifest={"last_event_id": 9})  # sha matches, id does not
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 3, r.stdout + r.stderr)
        self.assertIn("event id 4", r.stderr)
        self.assertEqual(os.listdir(self.tmpdir), [])

    def test_hub_that_will_not_start_exits_3(self):
        self.backup(1000, commit="deadbeefdeadbeef")  # unknown commit: the clone itself runs
        bad = os.path.join(self.t.name, "badclone")
        shutil.copytree(self.repo, bad)
        with open(os.path.join(bad, "modules", "hub", "hub.py"), "w") as f:
            f.write("raise SystemExit(7)\n")
        r = self.run_rh("--drill", RESTORE_REPO=bad)
        self.assertEqual(r.returncode, 3, r.stdout + r.stderr)


class Schema(Base):
    def test_schema_match_uses_manifest_commit_code(self):
        self.backup(1000)
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertRegex(r.stdout, r"phase code +\d+\.\ds commit schema=match")

    def test_unknown_commit_falls_back_to_main(self):
        self.backup(1000, commit="deadbeefdeadbeef")
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertRegex(r.stdout, r"phase code +\d+\.\ds main schema=match")

    def test_older_schema_is_migrated_on_start(self):
        # A real older copy: the schema of every migration but the newest,
        # found by number, so a new migration never breaks this (#2124).
        db = self.backup(1000)
        files = S.migration_files()
        self.assertGreater(len(files), 1)
        older = os.path.join(self.t.name, "older-migrations")
        os.makedirs(older)
        for _, path in files[:-1]:
            shutil.copy(path, older)
        os.remove(db)
        st = S.Store(db, Clock(), migrations=older)
        st.w.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        st.w.execute("PRAGMA journal_mode=DELETE")
        st.w.close()
        c = sqlite3.connect(db)
        self.assertEqual(c.execute("SELECT MAX(version) FROM schema_version").fetchone()[0], len(files) - 1)
        c.close()
        with open(db, "rb") as f:
            data = f.read()
        with open(db[:-3] + ".json") as f:
            m = json.load(f)
        m.update(sha256=hashlib.sha256(data).hexdigest(), size=len(data), last_event_id=0,
                 schema_version=len(files) - 1)
        with open(db[:-3] + ".json", "w") as f:
            json.dump(m, f)
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("main schema=older, migrates on start", r.stdout)

    def test_newer_schema_is_refused(self):
        self.backup(1000, schema_row=99)
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 2, r.stdout + r.stderr)
        self.assertIn("newer than the code", r.stdout)

    def test_newer_schema_skipped_older_copy_used(self):
        self.backup(1000, events=2)
        self.backup(2000, events=3, schema_row=99)
        r = self.run_rh("--drill")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("restored event=2 ", r.stdout)


class Safety(Base):
    def test_main_host_refusal_state_dir(self):
        self.backup(1000)
        os.makedirs(self.env["RESTORE_MAIN_STATE_DIR"])
        for args in (("--drill",), ("--preflight",), ()):
            r = self.run_rh(*args)
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
            self.assertIn("main host", r.stderr)
        self.assertEqual(os.listdir(self.tmpdir), [])
        self.assertFalse(os.path.exists(self.env["RESTORE_STATE_DIR"]))

    def test_main_host_refusal_socket(self):
        self.backup(1000)
        with open(self.env["RESTORE_MAIN_SOCKET"], "w"):
            pass
        self.assertEqual(self.run_rh("--drill").returncode, 1)

    def test_state_dir_inside_receive_dir_refused(self):
        self.backup(1000)
        r = self.run_rh("--drill", TMPDIR=self.bk)
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertEqual(sorted(os.listdir(self.bk)), ["hub-1000.db", "hub-1000.json"])

    def test_bad_usage(self):
        self.assertEqual(self.run_rh("--nope").returncode, 1)


class Preflight(Base):
    def test_all_ok_in_drill_context(self):
        self.backup(1000)
        r = self.run_rh("--preflight")  # no token file here, so tokens fails
        self.assertEqual(r.returncode, 1, r.stdout)
        self.assertIn("FAIL tokens", r.stdout)
        tok = os.path.join(self.t.name, "tokens.json")
        with open(tok, "w") as f:
            json.dump({"T": {"agent": "a", "role": "r"}}, f)
        r = self.run_rh("--preflight", RESTORE_TOKENS=tok)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for name in ("clone", "backups-dir", "disk", "newest-backup", "tokens"):
            self.assertRegex(r.stdout, r"(?m)^ok   %s" % name)
        self.assertEqual(os.listdir(self.tmpdir), [])  # starts nothing

    def test_fails_on_no_backup_and_full_disk(self):
        tok = os.path.join(self.t.name, "tokens.json")
        with open(tok, "w") as f:
            json.dump({"T": {}}, f)
        r = self.run_rh("--preflight", RESTORE_TOKENS=tok)
        self.assertEqual(r.returncode, 1)
        self.assertIn("FAIL newest-backup", r.stdout)
        self.backup(1000)
        r = self.run_rh("--preflight", RESTORE_TOKENS=tok, RESTORE_FAKE_DISK_PCT="95")
        self.assertEqual(r.returncode, 1)
        self.assertIn("FAIL disk", r.stdout)

    def test_bad_clone(self):
        self.backup(1000)
        r = self.run_rh("--preflight", RESTORE_REPO=self.t.name)
        self.assertIn("FAIL clone", r.stdout)


class RealMode(Base):
    def test_real_restore_keeps_hub_running_with_token_file(self):
        self.backup(1000)
        tok = os.path.join(self.t.name, "tokens.json")
        with open(tok, "w") as f:
            json.dump({"TOK": {"agent": "a", "role": "r"}}, f)
        r = self.run_rh(RESTORE_TOKENS=tok)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        pid = int(r.stdout.split("pid=")[1].split()[0])
        try:
            self.assertTrue(os.path.exists("/proc/%d" % pid))
            sub = os.listdir(self.env["RESTORE_STATE_DIR"])
            self.assertEqual(len(sub), 1)
            self.assertTrue(sub[0].startswith("restore-"))
            self.assertFalse(os.path.exists(os.path.join(self.bk, "hub-1000.db-wal")))
        finally:
            os.kill(pid, 15)


if __name__ == "__main__":
    unittest.main()
