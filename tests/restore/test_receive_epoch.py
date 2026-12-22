#!/usr/bin/env python3
"""Epoch in the backup manifest (#2070): receive-backup refuses lower epochs."""
import os, sqlite3, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_receive_backup as T


class Epoch(T.Base):
    def stored(self):
        return sorted(n for n in os.listdir(self.d) if n.endswith(".db"))

    def put(self, tick, epoch="absent"):
        m = None if epoch == "absent" else {"epoch": epoch}
        return self.run_rb(T.bundle(tick, self.good, dict(m or {}, last_event_id=5)))

    def test_lower_refused_old_kept(self):
        self.assertEqual(self.put(1000, 3).returncode, 0)
        r = self.put(2000, 2)
        self.assertEqual(r.returncode, 1)
        self.assertIn(b"stale epoch", r.stderr)
        self.assertEqual(self.stored(), ["hub-1000.db"])
        self.assertTrue(os.path.exists(os.path.join(self.d, "hub-1000.json")))

    def test_equal_and_higher_accepted(self):
        self.assertEqual(self.put(1000, 3).returncode, 0)
        self.assertEqual(self.put(2000, 3).returncode, 0)
        self.assertEqual(self.put(3000, 4).returncode, 0)
        self.assertEqual(len(self.stored()), 3)

    def test_missing_is_zero(self):
        self.assertEqual(self.put(1000).returncode, 0)
        self.assertEqual(self.put(2000, 0).returncode, 0)
        self.assertEqual(self.put(3000, 1).returncode, 0)
        self.assertEqual(self.put(4000).returncode, 1)  # 0 < 1

    def test_junk_epoch_refused(self):
        for bad in ("x", -1, True, 1.5):
            self.assertEqual(self.put(5000, bad).returncode, 1, bad)
        self.assertEqual(self.stored(), [])


class ShipCarriesEpoch(unittest.TestCase):
    def test_manifest_has_epoch(self):
        import json, subprocess, tarfile, io, tempfile
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        t = td.name
        db = os.path.join(t, "h.db")
        c = sqlite3.connect(db)
        c.execute("CREATE TABLE event (id INTEGER PRIMARY KEY)")
        c.execute("CREATE TABLE fence (epoch INTEGER)")
        c.execute("INSERT INTO fence VALUES (7)")
        c.commit(); c.close()
        out = os.path.join(t, "out.tgz")
        env = dict(os.environ, HUB_DB=db, SHIP_DIR=os.path.join(t, "s"),
                   SHIP_SEND_CMD="tee " + out)
        sb = os.path.join(T.ROOT, "modules", "restore", "ship-backup")
        r = subprocess.run([sb], env=env, capture_output=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        with tarfile.open(out) as tf:
            m = [n for n in tf.getnames() if n.endswith(".json")][0]
            self.assertEqual(json.load(tf.extractfile(m))["epoch"], 7)


if __name__ == "__main__":
    unittest.main()
