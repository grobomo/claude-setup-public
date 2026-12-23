#!/usr/bin/env python3
"""Sensor unread_attachment (#2284). usage: python3 -I tests/pain/test_sensor_unread_attachment.py"""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "unread-attachment")
H = 3600


def doc(msgs, opened=(), now=100 * H, hours=2):
    return {"now": now, "hours": hours, "messages": msgs, "opened": list(opened)}


def msg(ts, atts=("a.png",), id=7):
    return {"id": id, "ts": ts, "attachments": list(atts)}


class Unread(unittest.TestCase):
    def run_s(self, d, raw=None):
        with tempfile.TemporaryDirectory() as t:
            p = os.path.join(t, "a.json")
            with open(p, "w") as f:
                f.write(raw if raw is not None else json.dumps(d))
            r = subprocess.run([SENSOR, "x"], capture_output=True, text=True,
                               env={"PATH": "/usr/bin:/bin", "PAIN_ATTACHMENTS_FILE": p})
        return r.returncode, r.stdout

    def test_healthy(self):
        o = [{"message": 7, "attachment": "a.png"}]
        self.assertEqual(self.run_s(doc([msg(0)], o))[0], 0)
        self.assertEqual(self.run_s(doc([msg(0, [])]))[0], 0)  # no attachment
        self.assertEqual(self.run_s(doc([msg(99 * H)]))[0], 0)  # grace period

    def test_failing(self):
        rc, out = self.run_s(doc([msg(0, ["a.png", "b.png"])],
                                 [{"message": 7, "attachment": "a.png"}]))
        self.assertEqual(rc, 1)
        self.assertIn("7/b.png", out)
        self.assertNotIn("7/a.png", out)
        # opened for another message does not count
        self.assertEqual(self.run_s(doc([msg(0)], [{"message": 8, "attachment": "a.png"}]))[0], 1)

    def test_bad_input(self):
        self.assertEqual(self.run_s(None, raw="nope")[0], 1)
        self.assertEqual(self.run_s({"now": 1})[0], 1)
        self.assertEqual(self.run_s(doc([{"id": 1}]))[0], 1)


if __name__ == "__main__":
    unittest.main()
