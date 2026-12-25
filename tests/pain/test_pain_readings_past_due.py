#!/usr/bin/env python3
"""write-pain-readings stores past-due as signed minutes to the
nearest pending deadline (#3103).
usage: python3 -I tests/pain/test_pain_readings_past_due.py
"""
import json, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
TOOL = os.path.join(ROOT, "tools", "write-pain-readings")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "past-due")


class Readings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.dl = os.path.join(d, "deadlines.json")
        self.ps = os.path.join(d, "ps")
        with open(self.ps, "w") as f:
            f.write("10 60 claude\n")
        self.store = os.path.join(d, "rewards")
        self.out = os.path.join(self.store, "past-due.json")
        self.env = {"PATH": os.environ["PATH"], "PAIN_PS_FILE": self.ps,
                    "PAIN_REWARDS_DIR": self.store,
                    "PAIN_DEADLINES_FILE": self.dl}

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, rows):
        with open(self.dl, "w") as f:
            json.dump({"deadlines": rows}, f)

    def row(self, i, mins, state="pending"):
        return {"id": i, "state": state,
                "due_at": time.time() + mins * 60}

    def run_tool(self):
        return subprocess.run([sys.executable, "-I", TOOL],
                              env=self.env, capture_output=True,
                              text=True)

    def rec(self):
        with open(self.out) as f:
            return json.load(f)

    def test_ahead_margin_positive(self):
        self.write([self.row(1, 30), self.row(2, 90)])
        self.run_tool()
        d = self.rec()
        self.assertAlmostEqual(d["margin"], 30, delta=0.5)
        self.assertEqual((d["limit"], d["unit"]), (0, "minutes"))

    def test_late_margin_negative_sensor_agrees(self):
        self.write([self.row(1, -10), self.row(2, 30)])
        self.run_tool()
        self.assertAlmostEqual(self.rec()["margin"], -10, delta=0.5)
        s = subprocess.run([sys.executable, "-I", SENSOR],
                           env=self.env, capture_output=True)
        self.assertEqual(s.returncode, 1)

    def test_done_row_ignored(self):
        self.write([self.row(1, -10, "done"), self.row(2, 30)])
        self.run_tool()
        self.assertAlmostEqual(self.rec()["margin"], 30, delta=0.5)

    def test_no_pending_no_reading(self):
        self.write([self.row(1, -10, "done")])
        r = self.run_tool()
        self.assertIn("past-due: no pending deadlines", r.stdout)
        self.assertFalse(os.path.exists(self.out))

    def test_missing_file_rc1_others_written(self):
        r = self.run_tool()
        self.assertEqual(r.returncode, 1)
        self.assertIn("past-due", r.stderr)
        self.assertFalse(os.path.exists(self.out))
        self.assertTrue(os.path.exists(
            os.path.join(self.store, "session-overrun.json")))


if __name__ == "__main__":
    unittest.main()
