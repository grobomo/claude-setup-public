#!/usr/bin/env python3
"""Sensor unchecked_push (#2282). usage: python3 -I tests/pain/test_sensor_unchecked_push.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "unchecked-push")


class UncheckedPush(unittest.TestCase):
    def run_s(self, text=None, env=True):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "pushes.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_PUSHES_FILE"] = p
        return subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30).returncode

    def doc(self, pushes, checks):
        return json.dumps({"pushes": [{"tree": t} for t in pushes],
                           "checks": [{"tree": t, "ok": ok} for t, ok in checks]})

    def test_healthy(self):
        self.assertEqual(self.run_s(self.doc(["a1", "b2"], [("a1", True), ("b2", True)])), 0)
        self.assertEqual(self.run_s(self.doc([], [])), 0)

    def test_no_check_for_pushed_tree(self):
        # RCA 0005: the check ran on another tree than the one pushed
        self.assertEqual(self.run_s(self.doc(["b2"], [("a1", True)])), 1)

    def test_failed_check(self):
        self.assertEqual(self.run_s(self.doc(["a1"], [("a1", False)])), 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False), 1)
        self.assertEqual(self.run_s(), 1)  # file missing
        self.assertEqual(self.run_s("not json"), 1)
        self.assertEqual(self.run_s('{"pushes": []}'), 1)
        self.assertEqual(self.run_s('{"pushes": [{"x": 1}], "checks": []}'), 1)
        self.assertEqual(self.run_s('{"pushes": 5, "checks": []}'), 1)


if __name__ == "__main__":
    unittest.main()
