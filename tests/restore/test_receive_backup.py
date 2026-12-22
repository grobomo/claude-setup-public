#!/usr/bin/env python3
"""Tests for modules/restore/receive-backup (#1811, plan rebuild-phase-7 X3).

Each refusal keeps the old copy; retention runs on a fake clock and is
derived from file names only, so a restart changes nothing.
"""
import hashlib, io, json, os, sqlite3, subprocess, tarfile, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
RB = os.path.join(ROOT, "modules", "restore", "receive-backup")
DAY = 86400


def make_db(path, events):
    c = sqlite3.connect(path)
    c.execute("CREATE TABLE event (id INTEGER PRIMARY KEY, body TEXT)")
    c.executemany("INSERT INTO event VALUES (?, ?)", [(i, "e%d" % i) for i in range(1, events + 1)])
    c.commit()
    c.close()
    with open(path, "rb") as f:
        return f.read()


def bundle(tick, data, manifest=None, extra=(), db_name=None, link=False):
    m = {"last_event_id": None, "sha256": hashlib.sha256(data).hexdigest(),
         "size": len(data), "schema_version": 1, "hub_time": tick, "commit": "abc"}
    if manifest:
        m.update(manifest)
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        def add(name, b):
            ti = tarfile.TarInfo(name)
            ti.size = len(b)
            t.addfile(ti, io.BytesIO(b))
        if link:
            ti = tarfile.TarInfo(db_name or "hub-%d.db" % tick)
            ti.type, ti.linkname = tarfile.SYMTYPE, "/etc/passwd"
            t.addfile(ti)
        else:
            add(db_name or "hub-%d.db" % tick, data)
        add("hub-%d.json" % tick, json.dumps(m).encode())
        for name, b in extra:
            add(name, b)
    return buf.getvalue()


class Base(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.addCleanup(self.t.cleanup)
        self.d = os.path.join(self.t.name, "backups")
        self.dd = os.path.join(self.t.name, "deadman")
        self.clock = os.path.join(self.t.name, "clock")
        self.set_clock(100 * DAY)
        self.good = make_db(os.path.join(self.t.name, "src.db"), 5)
        self.env = dict(os.environ, RECEIVE_DIR=self.d, DEADMAN_DIR=self.dd,
                        RECEIVE_CLOCK_FILE=self.clock, PYTHONPATH="")
        for k in ("RECEIVE_MAX_BYTES", "HUB_CLOCK_FILE"):
            self.env.pop(k, None)
        self.env["RECEIVE_FAKE_DISK_PCT"] = "1"  # not the host's disk (#2070)

    def set_clock(self, t):
        with open(self.clock, "w") as f:
            f.write("%d\n" % t)

    def run_rb(self, stdin, **env):
        e = dict(self.env, **env)
        return subprocess.run([RB], input=stdin, env=e, capture_output=True, timeout=30)

    def send(self, tick, data=None, events=5, **kw):
        data = self.good if data is None else data
        man = dict({"last_event_id": events}, **kw.pop("manifest", {}))
        return self.run_rb(bundle(tick, data, manifest=man, **kw))

    def files(self):
        return sorted(n for n in os.listdir(self.d) if n.startswith("hub-"))

    def log(self):
        return open(os.path.join(self.d, "receive.log")).read()


class Accept(Base):
    def test_good_copy_stored_and_backup_ok(self):
        r = self.send(1000)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.files(), ["hub-1000.db", "hub-1000.json"])
        self.assertEqual(open(os.path.join(self.d, "hub-1000.db"), "rb").read(), self.good)
        self.assertEqual(open(os.path.join(self.dd, "backup-ok")).read(), "%d\n" % (100 * DAY))
        self.assertIn("receive-ok hub-1000 last_event_id=5", self.log())
        self.assertFalse([n for n in os.listdir(self.d) if "incoming" in n])


class Refuse(Base):
    """X3: every refusal exits 1, logs receive-failed, keeps the old copy, no backup-ok change."""

    def setUp(self):
        super().setUp()
        self.assertEqual(self.send(1000).returncode, 0)
        self.set_clock(100 * DAY + 600)
        self.before = self.files()
        self.ok_before = open(os.path.join(self.dd, "backup-ok")).read()

    def refused(self, r, why):
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn(why, r.stderr.decode())
        self.assertEqual(self.files(), self.before)
        self.assertEqual(open(os.path.join(self.d, "hub-1000.db"), "rb").read(), self.good)
        self.assertEqual(open(os.path.join(self.dd, "backup-ok")).read(), self.ok_before)
        self.assertIn("receive-failed", self.log().splitlines()[-1])
        self.assertFalse([n for n in os.listdir(self.d) if "incoming" in n])

    def test_bad_hash(self):
        self.refused(self.send(2000, manifest={"sha256": "0" * 64}), "sha256 mismatch")

    def test_corrupt_db(self):
        bad = bytearray(self.good)
        bad[len(bad) // 2:] = b"\xff" * (len(bad) - len(bad) // 2)
        bad = bytes(bad)  # hash matches the manifest: the db check must catch it
        self.refused(self.send(2000, data=bad), "")
        self.assertNotIn("sha256", self.log().splitlines()[-1])

    def test_not_a_db(self):
        self.refused(self.send(2000, data=b"hello" * 100), "not a usable db")

    def test_event_id_mismatch(self):
        self.refused(self.send(2000, events=4), "event id")

    def test_symlink_member(self):
        self.refused(self.send(2000, link=True), "bad member")

    def test_symlink_target_in_place(self):
        os.symlink(os.path.join(self.t.name, "elsewhere"), os.path.join(self.d, "hub-2000.db"))
        self.before = self.files()
        self.refused(self.send(2000), "symlink")
        self.assertFalse(os.path.exists(os.path.join(self.t.name, "elsewhere")))

    def test_path_member(self):
        self.refused(self.send(2000, db_name="../hub-2000.db"), "bad member")

    def test_extra_member(self):
        self.refused(self.send(2000, extra=[("evil.sh", b"x")]), "bad member")

    def test_existing_tick(self):
        self.refused(self.send(1000), "exists")

    def test_huge_claimed_size(self):
        self.refused(self.send(2000, manifest={"size": 1 << 30}), "manifest size refused")

    def test_huge_member(self):
        self.refused(self.run_rb(bundle(2000, self.good, {"last_event_id": 5}),
                                 RECEIVE_MAX_BYTES="1000"), "db too big")

    def test_disk_full(self):
        self.refused(self.run_rb(bundle(2000, self.good, {"last_event_id": 5}),
                                 RECEIVE_FAKE_DISK_PCT="80"), "disk")

    def test_garbage_stream(self):
        self.refused(self.run_rb(b"not a tar"), "bad stream")

    def test_original_command_ignored(self):
        flag = os.path.join(self.t.name, "pwned")
        r = self.run_rb(b"", SSH_ORIGINAL_COMMAND="touch %s" % flag)
        self.refused(r, "bad stream")
        self.assertFalse(os.path.exists(flag))


class Retention(Base):
    def ship(self, tick):
        self.set_clock(tick)
        r = self.send(tick)
        self.assertEqual(r.returncode, 0, r.stderr)

    def ticks(self):
        return sorted(int(n[4:-3]) for n in self.files() if n.endswith(".db"))

    def test_last_8_plus_7_daily(self):
        start = 100 * DAY
        every = 3 * 3600
        for i in range(9 * 8):  # 9 days, a copy every 3 h
            self.ship(start + i * every)
        t = self.ticks()
        now = start + (9 * 8 - 1) * every
        last8 = [now - k * every for k in range(8)]
        daily = [d * DAY + DAY - every for d in range(now // DAY - 6, now // DAY)]
        self.assertEqual(t, sorted(set(last8) | set(daily)))
        self.assertEqual(len(t), 8 + 6)  # today's newest is in the last 8
        for x in t:
            self.assertTrue(os.path.exists(os.path.join(self.d, "hub-%d.json" % x)))

    def test_restart_safe(self):
        for i in range(12):
            self.ship(100 * DAY + i * 900)
        self.assertEqual(len(self.ticks()), 8)
        first = self.ticks()
        # a run killed after writing its temp file leaves junk; the next run cleans it
        with open(os.path.join(self.d, ".incoming-99999.db"), "wb") as f:
            f.write(b"half")
        r = self.run_rb(b"junk")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.ticks(), first)
        self.assertFalse([n for n in os.listdir(self.d) if "incoming" in n])
        self.ship(100 * DAY + 12 * 900)
        self.assertEqual(self.ticks(), first[1:] + [100 * DAY + 12 * 900])

    def test_refusal_never_prunes(self):
        for d in (100, 101, 102):
            self.ship(d * DAY)
        for i in range(8):
            self.ship(103 * DAY + i * 900)
        before = self.ticks()
        self.assertEqual(len(before), 11)  # 3 daily copies expire at day 120
        self.set_clock(120 * DAY)
        r = self.run_rb(bundle(120 * DAY, self.good, {"last_event_id": 5, "sha256": "0" * 64}))
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.ticks(), before)


if __name__ == "__main__":
    unittest.main()
