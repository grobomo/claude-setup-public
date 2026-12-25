#!/usr/bin/env python3
"""write-pain-readings stores session-overrun with a signed margin (#3069).
usage: python3 -I tests/pain/test_pain_readings_session_overrun.py
"""
import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "..", "tools", "write-pain-readings")


class Readings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.ps = os.path.join(self.tmp.name, "ps")
        self.store = os.path.join(self.tmp.name, "rewards")
        self.out = os.path.join(self.store, "session-overrun.json")

    def tearDown(self):
        self.tmp.cleanup()

    def run_tool(self, text, path=None):
        with open(self.ps, "w") as f:
            f.write(text)
        env = {"PATH": os.environ["PATH"], "PAIN_PS_FILE": path or self.ps,
               "PAIN_REWARDS_DIR": self.store, "PAIN_SESSION_MAX_MIN": "60"}
        return subprocess.run([sys.executable, "-I", TOOL], env=env, capture_output=True, text=True)

    def rec(self):
        with open(self.out) as f:
            return json.load(f)

    def test_healthy_margin_is_positive(self):
        self.run_tool("10 1200 claude\n11 99999 bash\n")
        d = self.rec()
        self.assertEqual((d["value"], d["limit"], d["margin"], d["unit"]), (20, 60, 40, "minutes"))

    def test_at_the_limit_margin_is_zero(self):
        self.run_tool("10 3600 claude\n")
        self.assertEqual(self.rec()["margin"], 0)

    def test_over_the_limit_margin_is_negative(self):
        self.run_tool("10 3600 claude\n11 4800 claude\n")
        self.assertEqual(self.rec()["margin"], -20)

    def test_no_claude_process_is_full_headroom(self):
        self.run_tool("11 99999 bash\n")
        self.assertEqual(self.rec()["margin"], 60)

    def test_broken_input_stores_nothing_and_fails(self):
        for text in ("10 notanumber claude\n", "10\n10 5 claude\n"):
            r = self.run_tool(text)
            self.assertEqual(r.returncode, 1)
            self.assertIn("session-overrun", r.stderr)
            self.assertFalse(os.path.exists(self.out))
        r = self.run_tool("", path=os.path.join(self.tmp.name, "missing"))
        self.assertEqual(r.returncode, 1)
        self.assertFalse(os.path.exists(self.out))


if __name__ == "__main__":
    unittest.main()
