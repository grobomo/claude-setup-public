#!/usr/bin/env python3
"""Sensor idle_with_work (#2288). usage: python3 -I tests/pain/test_sensor_idle_with_work.py"""
import json, os, subprocess, tempfile, time, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "idle-with-work")


def DATA(startable, *mins):
    idle = [{"slot": "w%d" % i, "idleSince": time.strftime(
        "%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - m * 60))} for i, m in enumerate(mins, 1)]
    return json.dumps({"startable": startable, "idle": idle})


class IdleWithWork(unittest.TestCase):
    def run_s(self, text=None, env=True, limit=None):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        if limit is not None:
            e["PAIN_IDLE_LIMIT_MIN"] = limit
        if env:
            td = tempfile.TemporaryDirectory()
            self.addCleanup(td.cleanup)
            p = os.path.join(td.name, "i.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_IDLE_FILE"] = p
        r = subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30)
        return r.returncode, r.stdout.decode()

    def test_short_idle(self):
        self.assertEqual(self.run_s(DATA(3, 5))[0], 0)

    def test_long_idle_with_cards(self):
        rc, out = self.run_s(DATA(3, 5, 30))
        self.assertEqual(rc, 1)
        self.assertIn("w2", out)
        self.assertNotIn("w1", out)

    def test_long_idle_no_cards(self):
        self.assertEqual(self.run_s(DATA(0, 300))[0], 0)

    def test_no_idle_slots(self):
        self.assertEqual(self.run_s(DATA(5))[0], 0)

    def test_limit_from_env(self):
        self.assertEqual(self.run_s(DATA(1, 30), limit="60")[0], 0)
        self.assertEqual(self.run_s(DATA(1, 30), limit="10")[0], 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False)[0], 1)
        self.assertEqual(self.run_s()[0], 1)  # file missing
        self.assertEqual(self.run_s("not json")[0], 1)
        self.assertEqual(self.run_s("[]")[0], 1)
        self.assertEqual(self.run_s('{"startable": 1}')[0], 1)
        self.assertEqual(self.run_s('{"startable": "1", "idle": []}')[0], 1)
        self.assertEqual(self.run_s('{"startable": 1, "idle": [{"slot": "w1", "idleSince": "x"}]}')[0], 1)
        self.assertEqual(self.run_s(DATA(1), limit="abc")[0], 1)


if __name__ == "__main__":
    unittest.main()
