#!/usr/bin/env python3
"""Sensor data_wiped (#2282). usage: python3 -I tests/pain/test_sensor_data_wiped.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "data-wiped")


class DataWiped(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.tmp = td.name
        self.data = os.path.join(td.name, "remote")
        os.mkdir(self.data)
        self.base = os.path.join(td.name, "base.json")

    def put(self, rel, text):
        p = os.path.join(self.data, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)

    def run_s(self, baseline=None, data=True, base=True):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if baseline is not None:
            with open(self.base, "w") as f:
                f.write(baseline if isinstance(baseline, str) else json.dumps(baseline))
        if data:
            e["PAIN_DATA_DIR"] = self.data
        if base:
            e["PAIN_BASELINE_FILE"] = self.base
        return subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30).returncode

    def test_healthy(self):
        self.put("h1/messages.log", "line\n")
        self.assertEqual(self.run_s({"files": 3, "bytes": 900}), 0)
        # an empty baseline: nothing was there to lose
        os.remove(os.path.join(self.data, "h1", "messages.log"))
        self.assertEqual(self.run_s({"files": 0, "bytes": 0}), 0)

    def test_wiped(self):
        self.assertEqual(self.run_s({"files": 3, "bytes": 900}), 1)  # dir empty
        self.put("h1/messages.log", "")  # files left, size zero
        self.assertEqual(self.run_s({"files": 3, "bytes": 900}), 1)
        self.put("h1/messages.log", "line\n")  # the fix: logs arrive again
        self.assertEqual(self.run_s({"files": 3, "bytes": 900}), 0)

    def test_bad_input(self):
        self.put("a.log", "x")
        self.assertEqual(self.run_s({"files": 1, "bytes": 1}, data=False), 1)
        self.assertEqual(self.run_s({"files": 1, "bytes": 1}, base=False), 1)
        os.remove(self.base)
        self.assertEqual(self.run_s(), 1)  # baseline file missing
        self.assertEqual(self.run_s("not json"), 1)
        self.assertEqual(self.run_s({"files": 1}), 1)
        self.assertEqual(self.run_s({"files": "x", "bytes": 1}), 1)
        self.assertEqual(self.run_s({"files": -1, "bytes": 1}), 1)
        os.rename(self.data, self.data + ".gone")  # dir missing
        self.assertEqual(self.run_s({"files": 1, "bytes": 1}), 1)


if __name__ == "__main__":
    unittest.main()
