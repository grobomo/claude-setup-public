#!/usr/bin/env python3
"""Sensor worker-unsaved (#2285). usage: python3 -I tests/pain/test_sensor_worker_unsaved.py"""
import os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "worker-unsaved")


class WorkerUnsaved(unittest.TestCase):
    def run_s(self, text=None, env=True, raw=None):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "journal.txt")
            if raw is not None:
                open(p, "wb").write(raw)
            elif text is not None:
                open(p, "w").write(text)
            e["PAIN_JOURNAL_FILE"] = p
        return subprocess.run([SENSOR, "c1"], env=e, capture_output=True,
                              text=True, timeout=30)

    def test_clean(self):
        r = self.run_s("stop-all: #12 w1 work: saved (3 files)\nother line\n")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.run_s("").returncode, 0)

    def test_not_saved_why(self):
        r = self.run_s("ok\nstop-all: #12 w2 work: NOT SAVED (worker-ctl: bad command)\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("NOT SAVED (worker-ctl: bad command)", r.stdout)

    def test_old_placeholder(self):
        r = self.run_s("stop-all: #9 w3 work: remote: not saved\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("remote: not saved", r.stdout)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False).returncode, 1)
        self.assertEqual(self.run_s().returncode, 1)  # file missing
        self.assertEqual(self.run_s(raw=b"\xff\xfe bad").returncode, 1)


if __name__ == "__main__":
    unittest.main()
