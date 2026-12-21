#!/usr/bin/env python3
"""Tests for the backup-stale alert in modules/deadman/deadman-check (#1827)."""
import glob, json, os, subprocess, tempfile, unittest

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules")
CHECK = os.path.join(R, "deadman", "deadman-check")
FRESH = os.path.join(R, "watchdog", "checks.d", "backup-fresh")
M = 60


class T(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory(); self.addCleanup(d.cleanup)
        self.d = os.path.join(d.name, "dm"); self.out = os.path.join(d.name, "out")
        os.makedirs(self.d)
        self.clock = os.path.join(d.name, "clock")
        self.env = dict(os.environ, DEADMAN_DIR=self.d, DEADMAN_CLOCK_FILE=self.clock,
                        DEADMAN_CHANNELS="file:" + self.out, DEADMAN_RESTORE_CMD="restore-hub --go")

    def put(self, name, v):
        open(os.path.join(self.d, name), "w").write(str(v) + "\n")

    def ping(self, at):
        open(os.path.join(self.d, "ping.json"), "w").write(json.dumps({"at": at, "failed": False}))

    def run_at(self, t, script=CHECK):
        open(self.clock, "w").write(str(t))
        return subprocess.run([script], env=self.env, capture_output=True, text=True, timeout=60)

    def notes(self, kind):
        return sorted(glob.glob(os.path.join(self.out, kind + "-*.txt")))

    def test_stale_alerts_with_text_and_command(self):
        self.put("backup-ok", 1000); self.ping(1000 + 36 * M)
        self.assertEqual(self.run_at(1000 + 34 * M).returncode, 0)
        self.assertEqual(self.notes("alert"), [])
        self.run_at(1000 + 36 * M)
        a = self.notes("alert")
        self.assertEqual(len(a), 1)
        txt = open(a[0]).read()
        self.assertIn("backup stale", txt); self.assertIn("restore-hub --go", txt)

    def test_latch_stale_fresh_stale(self):
        self.put("backup-ok", 0)
        for t in (36, 37, 38):  # one outage, one alert
            self.ping(t * M); self.run_at(t * M)
        self.assertEqual(len(self.notes("alert")), 1)
        self.put("backup-ok", 40 * M); self.ping(40 * M); self.run_at(40 * M)
        self.assertEqual(len(self.notes("recovered")), 1)
        self.ping(80 * M); self.run_at(80 * M)
        self.assertEqual(len(self.notes("alert")), 2)
        self.assertEqual(len(self.notes("recovered")), 1)

    def test_missing_ping_with_fresh_backup_still_alerts(self):
        self.ping(0); self.put("backup-ok", 50 * M)
        self.run_at(50 * M)
        a = self.notes("alert")
        self.assertEqual(len(a), 1)
        self.assertNotIn("backup stale", open(a[0]).read())

    def test_no_backup_file_is_quiet(self):
        self.ping(100 * M)
        self.assertEqual(self.run_at(100 * M).returncode, 0)
        self.assertEqual(self.notes("alert"), [])

    def test_watchdog_check(self):
        self.assertEqual(self.run_at(5, FRESH).returncode, 0)
        self.put("backup-ok", 0)
        self.assertEqual(self.run_at(34 * M, FRESH).returncode, 0)
        self.assertEqual(self.run_at(36 * M, FRESH).returncode, 1)


if __name__ == "__main__":
    unittest.main()
