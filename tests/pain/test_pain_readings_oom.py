#!/usr/bin/env python3
"""write-pain-readings stores resource-oom with a signed margin (#3054).
usage: python3 -I tests/pain/test_pain_readings_oom.py
"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")


class Readings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.mem = os.path.join(self.tmp.name, "meminfo")
        self.store = os.path.join(self.tmp.name, "rewards")

    def tearDown(self):
        self.tmp.cleanup()

    def run_tool(self, total, avail, pct="8", text=None):
        with open(self.mem, "w") as f:
            f.write(text if text is not None else
                    "MemTotal: %d kB\nMemFree: 1 kB\nMemAvailable: %d kB\n" % (total, avail))
        prs = os.path.join(self.tmp.name, "prs.json")
        with open(prs, "w") as f:
            f.write("[]")
        base = os.path.join(self.tmp.name, "base.json")
        with open(base, "w") as f:
            f.write('{"files": 0, "bytes": 0}')
        dl = os.path.join(self.tmp.name, "deadlines.json")
        with open(dl, "w") as f:
            f.write('{"deadlines": []}')
        env = {"PATH": os.environ["PATH"], "PAIN_MEMINFO_FILE": self.mem,
               "PAIN_REWARDS_DIR": self.store, "PAIN_MEM_MIN_PCT": pct,
               "PAIN_PRS_FILE": prs, "PAIN_DEADLINES_FILE": dl,
               "PAIN_BASELINE_FILE": base, "PAIN_DATA_DIR": self.tmp.name}
        return subprocess.run([sys.executable, "-I", TOOL], env=env, capture_output=True, text=True)

    def rec(self):
        with open(os.path.join(self.store, "resource-oom.json")) as f:
            return json.load(f)

    def test_healthy_margin_is_positive(self):
        r = self.run_tool(1000000, 350000)
        self.assertEqual(r.returncode, 0, r.stderr)
        d = self.rec()
        self.assertEqual((d["sensor"], d["value"], d["limit"], d["margin"], d["unit"]),
                         ("resource-oom", 35, 8, 27, "percent"))
        self.assertGreater(d["checked_at"], 1700000000)

    def test_in_pain_margin_is_negative(self):
        self.assertEqual(self.run_tool(1000000, 30000).returncode, 0)
        self.assertEqual(self.rec()["margin"], -5)

    def test_store_is_not_the_responder_state_dir(self):
        self.run_tool(1000, 500)
        self.assertNotIn("pain-responder", self.store)
        sys.path.insert(0, os.path.join(HERE, "..", "..", "modules", "pain"))
        import rewards
        self.assertNotIn("pain-responder", rewards.rewards_dir())

    def test_bad_input_fails_on_stderr_and_stores_nothing(self):
        r = self.run_tool(0, 0, text="garbage\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("resource-oom", r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.store, "resource-oom.json")))
        self.assertEqual(self.run_tool(0, 0).returncode, 1)  # MemTotal 0

    def test_unit_wiring(self):
        p = os.path.join(HERE, "..", "..", "modules", "clock", "user-jobs-fast.d", "pain-restarts")
        t = open(p).read()
        # the job builds the path as "$tl/write-pain-readings", tl = root/tools
        self.assertIn('tl=$(cd "$root/tools"', t)
        self.assertIn("$tl/write-pain-readings", t)


if __name__ == "__main__":
    unittest.main()
