#!/usr/bin/env python3
"""Sensor data_wiped (#2282). usage: python3 -I tests/pain/test_sensor_data_wiped.py"""
import io, json, os, runpy, subprocess, tempfile, unittest
from contextlib import redirect_stdout
from unittest import mock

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

    def run_inproc(self, baseline):
        """Run the sensor in-process, counting the dirs os.walk yields."""
        with open(self.base, "w") as f:
            json.dump(baseline, f)
        real, seen = os.walk, []

        def walk(*a, **k):
            for t in real(*a, **k):
                seen.append(t[0])
                yield t
        env = {"PAIN_DATA_DIR": self.data, "PAIN_BASELINE_FILE": self.base}
        out = io.StringIO()
        with mock.patch.dict(os.environ, env), mock.patch("os.walk", walk), \
                redirect_stdout(out):
            try:
                runpy.run_path(SENSOR, run_name="__main__")
                code = 0
            except SystemExit as e:
                code = e.code or 0
        return code, len(seen), out.getvalue()

    def test_stops_at_first_data_file(self):  # #3625
        for i in range(50):
            for j in range(10):
                self.put("d%02d/f%d.log" % (i, j), "line\n")
        code, dirs, _ = self.run_inproc({"files": 500, "bytes": 500})
        self.assertEqual(code, 0)
        self.assertLessEqual(dirs, 2)

    def test_only_empty_files_inproc(self):
        for i in range(3):
            self.put("d%d/f.log" % i, "")
        code, _, out = self.run_inproc({"files": 3, "bytes": 900})
        self.assertEqual(code, 1)
        self.assertTrue(out.startswith("data wiped:"), out)

    def test_only_data_is_symlink(self):
        tgt = os.path.join(self.tmp, "outside.log")
        with open(tgt, "w") as f:
            f.write("line\n")
        self.put("d/empty.log", "")
        os.symlink(tgt, os.path.join(self.data, "d", "link.log"))
        code, _, out = self.run_inproc({"files": 3, "bytes": 900})
        self.assertEqual(code, 1)
        self.assertTrue(out.startswith("data wiped:"), out)

    def test_empty_baseline_inproc(self):
        self.put("d/empty.log", "")
        code, _, _ = self.run_inproc({"files": 0, "bytes": 0})
        self.assertEqual(code, 0)


if __name__ == "__main__":
    unittest.main()
