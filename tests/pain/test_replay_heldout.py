#!/usr/bin/env python3
"""replay_heldout.py (#3182). usage: python3 -I tests/pain/test_replay_heldout.py"""
import os, subprocess, sys, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.environ.get("REPLAY_HELDOUT_PY") or os.path.join(HERE, "..", "..", "modules", "pain", "heldout", "replay_heldout.py")
FX = os.path.join(HERE, "fixtures", "heldout")
SENS = os.path.join(FX, "sensors")


def go(*a):
    return subprocess.run([sys.executable, "-I", TOOL, *a], capture_output=True, text=True)


class Replay(unittest.TestCase):
    def test_mixed(self):
        r = go(os.path.join(FX, "mixed"), SENS)
        self.assertEqual((r.returncode, r.stdout), (1, "passed 2 failed 1\n"))

    def test_all_pass(self):
        r = go(os.path.join(FX, "allpass"), SENS)
        self.assertEqual((r.returncode, r.stdout), (0, "passed 2 failed 0\n"))

    def test_no_leak(self):
        for d in ("mixed", "allpass"):
            r = go(os.path.join(FX, d), SENS)
            self.assertNotIn("secret", r.stdout + r.stderr)
            self.assertNotIn("echo-sensor", r.stdout + r.stderr)

    def test_usage(self):
        self.assertEqual(go().returncode, 2)
        self.assertEqual(go("/nonexistent-x", SENS).returncode, 2)
        self.assertEqual(go(os.path.join(FX, "mixed"), "/nonexistent-x").returncode, 2)

    def test_missing_sensor_is_fail(self):
        r = go(os.path.join(FX, "mixed"), os.path.join(FX, "allpass"))
        self.assertEqual((r.returncode, r.stdout), (1, "passed 0 failed 3\n"))


if __name__ == "__main__":
    unittest.main()
