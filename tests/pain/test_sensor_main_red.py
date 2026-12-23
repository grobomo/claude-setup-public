#!/usr/bin/env python3
"""Sensor main_red (#2288). usage: python3 -I tests/pain/test_sensor_main_red.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "main-red")


def RUN(day, conclusion, status="completed"):
    return {"conclusion": conclusion, "createdAt": "2026-12-%02dT10:00:00Z" % day, "status": status}


class MainRed(unittest.TestCase):
    def run_s(self, text=None, env=True):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "r.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_MAIN_RUNS_FILE"] = p
        r = subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30)
        return r.returncode, r.stdout.decode()

    def test_green(self):
        self.assertEqual(self.run_s(json.dumps([RUN(2, "success"), RUN(1, "failure")]))[0], 0)

    def test_red(self):
        rc, out = self.run_s(json.dumps([RUN(1, "success"), RUN(2, "failure")]))
        self.assertEqual(rc, 1)
        self.assertIn("main red", out)

    def test_in_progress_ignored(self):
        runs = [RUN(3, "", "in_progress"), RUN(2, "failure")]
        self.assertEqual(self.run_s(json.dumps(runs))[0], 1)
        runs = [RUN(3, "", "in_progress"), RUN(2, "success")]
        self.assertEqual(self.run_s(json.dumps(runs))[0], 0)

    def test_cancelled_not_red(self):
        self.assertEqual(self.run_s(json.dumps([RUN(2, "cancelled")]))[0], 0)

    def test_empty(self):
        self.assertEqual(self.run_s("[]")[0], 0)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False)[0], 1)
        self.assertEqual(self.run_s()[0], 1)  # file missing
        self.assertEqual(self.run_s("not json")[0], 1)
        self.assertEqual(self.run_s('{"a": 1}')[0], 1)
        self.assertEqual(self.run_s('[{"status": "completed"}]')[0], 1)
        self.assertEqual(self.run_s('[{"status":"completed","conclusion":"failure","createdAt":"x"}]')[0], 1)


if __name__ == "__main__":
    unittest.main()
