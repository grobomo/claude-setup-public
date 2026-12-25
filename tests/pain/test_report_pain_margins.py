#!/usr/bin/env python3
"""report-pain-margins prints the rewards store sorted, read-only (#3105).
usage: python3 -I tests/pain/test_report_pain_margins.py
"""
import json, os, subprocess, sys, tempfile, time, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "report-pain-margins")


class Report(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = os.path.join(self.tmp.name, "store")
        os.mkdir(self.d)

    def tearDown(self):
        self.tmp.cleanup()

    def put(self, sensor, margin, unit="percent", age=10, runs=3, pain=None):
        rec = {"sensor": sensor, "margin": margin, "unit": unit, "clean_runs": runs,
               "checked_at": int(time.time()) - age, "last_pain_at": pain}
        with open(os.path.join(self.d, sensor + ".json"), "w") as f:
            json.dump(rec, f)

    def run_tool(self, d=None):
        env = dict(os.environ, PAIN_REWARDS_DIR=d or self.d)
        p = subprocess.run([sys.executable, "-I", TOOL], env=env,
                           capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        return p.stdout.splitlines()

    def test_sorted_by_margin(self):
        self.put("bbb", 5)
        self.put("aaa", 20)
        self.put("ccc", -2, pain=int(time.time()) - 600)
        out = self.run_tool()
        self.assertEqual([l.split()[0] for l in out], ["ccc", "bbb", "aaa"])
        self.assertIn("PAIN", out[0])
        self.assertIn("10m", out[0])
        self.assertIn("ok", out[1])

    def test_stale(self):
        self.put("old", 5, age=5000)
        self.put("new", 6)
        out = self.run_tool()
        self.assertTrue(out[0].startswith("old") and out[0].endswith("stale"))
        self.assertNotIn("stale", out[1])

    def test_null_margin(self):
        self.put("nul", None)
        self.put("val", 1)
        out = self.run_tool()
        self.assertEqual(out[0].split()[:2], ["nul", "-"])
        self.assertTrue(out[0].endswith("?"))

    def test_empty_and_missing(self):
        for d in (self.d, os.path.join(self.tmp.name, "nope")):
            self.assertEqual(self.run_tool(d), ["no readings"])

    def test_width(self):
        self.put("a-very-long-sensor-name-indeed-yes", -123456.789,
                 unit="minutes", runs=99999, pain=1)
        self.put("session-overrun", 12.5, unit="minutes", age=5000)
        for l in self.run_tool():
            self.assertLessEqual(len(l), 38, l)

    def test_read_only(self):
        self.put("x", 1)
        before = sorted((n, os.stat(os.path.join(self.d, n)).st_mtime_ns)
                        for n in os.listdir(self.d))
        self.run_tool()
        after = sorted((n, os.stat(os.path.join(self.d, n)).st_mtime_ns)
                       for n in os.listdir(self.d))
        self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
