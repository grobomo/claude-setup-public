#!/usr/bin/env python3
"""Sensor guard_refused (#2284). usage: python3 -I tests/pain/test_sensor_guard_refused.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "guard-refused")


def p(subject, ts, status):
    return {"subject": subject, "ts": ts, "status": status}


class Guard(unittest.TestCase):
    def run_s(self, posts, raw=None):
        with tempfile.TemporaryDirectory() as t:
            f = os.path.join(t, "g.json")
            with open(f, "w") as h:
                h.write(raw if raw is not None else json.dumps({"posts": posts}))
            r = subprocess.run([SENSOR, "x"], capture_output=True, text=True,
                               env={"PATH": "/usr/bin:/bin", "PAIN_GUARD_FILE": f})
        return r.returncode, r.stdout

    def test_healthy(self):
        self.assertEqual(self.run_s([])[0], 0)
        self.assertEqual(self.run_s([p("r", 1, "accepted")])[0], 0)
        self.assertEqual(self.run_s([p("r", 1, "refused"), p("r", 2, "accepted")])[0], 0)

    def test_failing(self):
        rc, out = self.run_s([p("r", 1, "refused")])
        self.assertEqual(rc, 1)
        self.assertIn("r", out)
        # an accepted post BEFORE the refusal does not clear it
        self.assertEqual(self.run_s([p("r", 1, "accepted"), p("r", 2, "refused")])[0], 1)
        # same time is not "after"
        self.assertEqual(self.run_s([p("r", 1, "refused"), p("r", 1, "accepted")])[0], 1)
        # another subject's accepted post does not clear it
        self.assertEqual(self.run_s([p("r", 1, "refused"), p("o", 2, "accepted")])[0], 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(None, raw="nope")[0], 1)
        self.assertEqual(self.run_s([{"subject": "r"}])[0], 1)
        self.assertEqual(self.run_s([p("r", 1, "weird")])[0], 1)


if __name__ == "__main__":
    unittest.main()
