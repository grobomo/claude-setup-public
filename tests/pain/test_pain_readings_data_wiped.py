#!/usr/bin/env python3
"""write-pain-readings stores data-wiped with a signed margin (#3093).
usage: python3 -I tests/pain/test_pain_readings_data_wiped.py
"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")


class Readings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        d = self.tmp.name
        self.data = os.path.join(d, "data")
        os.makedirs(self.data)
        self.base = os.path.join(d, "base.json")
        self.ps = os.path.join(d, "ps")
        with open(self.ps, "w") as f:
            f.write("10 60 claude\n")
        self.store = os.path.join(d, "rewards")
        self.out = os.path.join(self.store, "data-wiped.json")

    def tearDown(self):
        self.tmp.cleanup()

    def files(self, n):
        for i in range(n):
            with open(os.path.join(self.data, "f%d" % i), "w") as f:
                f.write("x")

    def run_tool(self, base_files=4, raw=None):
        with open(self.base, "w") as f:
            f.write(raw if raw is not None else
                    json.dumps({"files": base_files, "bytes": 4}))
        env = {"PATH": os.environ["PATH"], "PAIN_PS_FILE": self.ps,
               "PAIN_REWARDS_DIR": self.store, "PAIN_DATA_DIR": self.data,
               "PAIN_BASELINE_FILE": self.base}
        return subprocess.run([sys.executable, "-I", TOOL], env=env,
                              capture_output=True, text=True)

    def rec(self):
        with open(self.out) as f:
            return json.load(f)

    def test_intact_data_positive_margin(self):
        self.files(4)
        self.run_tool(4)
        d = self.rec()
        self.assertEqual((d["value"], d["limit"], d["margin"], d["unit"]),
                         (1, 0, 1, "ratio"))

    def test_half_left_margin_half(self):
        self.files(2)
        self.run_tool(4)
        self.assertEqual(self.rec()["margin"], 0.5)

    def test_emptied_dir_margin_zero(self):
        self.run_tool(4)
        self.assertLessEqual(self.rec()["margin"], 0)
        self.assertEqual(self.rec()["clean_runs"], 0)

    def test_empty_baseline_is_healthy(self):
        self.run_tool(0)
        self.assertEqual(self.rec()["margin"], 1)

    def test_bad_input_stores_nothing(self):
        for raw in ("{}", "not json", '{"files": -1}', "[1]"):
            r = self.run_tool(raw=raw)
            self.assertEqual(r.returncode, 1, raw)
            self.assertIn("data-wiped", r.stderr)
            self.assertFalse(os.path.exists(self.out), raw)


if __name__ == "__main__":
    unittest.main()
