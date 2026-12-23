#!/usr/bin/env python3
"""worker-unsaved and producer-heartbeat raise their catalog kind under
PAIN_RAISE=1 (#2334, part of #1728). usage: python3 -I tests/pain/test_sensor_raise_unsaved_heartbeat.py
A stub PAIN_CMD records its argv. Bad input + PAIN_RAISE=1 -> one call with
the catalog kind; PAIN_RAISE unset or good input -> no call; exit codes same."""
import json, os, shutil, subprocess, sys, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENS = os.path.join(ROOT, "modules", "pain", "sensors")
CAT = json.load(open(os.path.join(ROOT, "modules", "pain", "catalog.json")))["kinds"]


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.d, True)
        self.log = os.path.join(self.d, "argv")
        self.stub = os.path.join(self.d, "stub")
        with open(self.stub, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> "%s"\n' % self.log)
        os.chmod(self.stub, 0o755)

    def run_s(self, name, raise_on, **env):
        e = {"PATH": os.environ["PATH"], "PAIN_CMD": self.stub}
        if raise_on:
            e["PAIN_RAISE"] = "1"
        e.update(env)
        return subprocess.run([sys.executable, "-I", os.path.join(SENS, name)], env=e,
                              capture_output=True).returncode

    def calls(self):
        return open(self.log).read().splitlines() if os.path.exists(self.log) else []

    def journal(self, text):
        p = os.path.join(self.d, "j")
        open(p, "w").write(text)
        return {"PAIN_JOURNAL_FILE": p}

    def stamp(self, age_s):
        p = os.path.join(self.d, "hb")
        open(p, "w").close()
        t = time.time() - age_s
        os.utime(p, (t, t))
        return {"PAIN_HEARTBEAT_FILE": p}

    def test_unsaved_raises_catalog_kind(self):
        self.assertEqual(self.run_s("worker-unsaved", True, **self.journal("x NOT SAVED (why)\n")), 1)
        c = self.calls()
        self.assertEqual(len(c), 1)
        self.assertIn("--kind unsaved_work", c[0])
        self.assertIn("--source rca.0028", c[0])
        self.assertIn("--retry-s 0", c[0])
        self.assertIn("unsaved_work", CAT)

    def test_unsaved_no_raise(self):
        self.assertEqual(self.run_s("worker-unsaved", False, **self.journal("NOT SAVED\n")), 1)
        self.assertEqual(self.run_s("worker-unsaved", True, **self.journal("all fine\n")), 0)
        self.assertEqual(self.run_s("worker-unsaved", True), 1)  # missing input
        self.assertEqual(self.calls(), [])

    def test_heartbeat_raises_catalog_kind(self):
        self.assertEqual(self.run_s("producer-heartbeat", True, **self.stamp(3600)), 2)
        c = self.calls()
        self.assertEqual(len(c), 1)
        self.assertIn("--kind producer_stale", c[0])
        self.assertIn("--severity 2", c[0])
        self.assertEqual(CAT["producer_stale"]["sensor"], "producer-heartbeat")

    def test_heartbeat_no_raise(self):
        self.assertEqual(self.run_s("producer-heartbeat", False, **self.stamp(3600)), 2)
        self.assertEqual(self.run_s("producer-heartbeat", True, **self.stamp(5)), 0)
        self.assertEqual(self.run_s("producer-heartbeat", True), 1)
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()
