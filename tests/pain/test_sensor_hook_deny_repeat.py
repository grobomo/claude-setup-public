#!/usr/bin/env python3
"""Sensor hook_deny_repeat (#2335). usage: python3 -I tests/pain/test_sensor_hook_deny_repeat.py"""
import json, os, stat, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "hook-deny-repeat")


def D(count, task="card-1", hook="guard-push"):
    return {"task": task, "hook": hook, "count": count}


class HookDenyRepeat(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.dir = td.name
        self.log = os.path.join(td.name, "calls.log")
        self.fake = os.path.join(td.name, "fake-pain-raise")
        with open(self.fake, "w") as f:
            f.write('#!/bin/sh\necho "$*" >> "%s"\n' % self.log)
        os.chmod(self.fake, stat.S_IRWXU)

    def run_s(self, text=None, env=True, raise_=False):
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "PAIN_CMD": self.fake}
        if raise_:
            e["PAIN_RAISE"] = "1"
        if env:
            p = os.path.join(self.dir, "d.json")
            if text is not None:
                with open(p, "w") as f:
                    f.write(text)
            e["PAIN_HOOK_DENIALS_FILE"] = p
        return subprocess.run([SENSOR, "c1"], env=e, capture_output=True, timeout=30).returncode

    def calls(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log) as f:
            return f.read().splitlines()

    def j(self, *rows):
        return json.dumps({"denials": list(rows)})

    def test_two_denials_ok(self):
        self.assertEqual(self.run_s(self.j(D(2)), raise_=True), 0)
        self.assertEqual(self.run_s(self.j(), raise_=True), 0)
        self.assertEqual(self.calls(), [])

    def test_three_denials_read_only(self):
        self.assertEqual(self.run_s(self.j(D(3))), 1)
        self.assertEqual(self.calls(), [])

    def test_three_denials_raise_once(self):
        # two hooks over the threshold on one task: still one raise
        rows = self.j(D(3), D(5, hook="guard-sudo"), D(2, task="card-2"))
        self.assertEqual(self.run_s(rows, raise_=True), 1)
        c = self.calls()
        self.assertEqual(len(c), 1, c)
        self.assertIn("--kind hook_deny_repeat", c[0])
        self.assertIn("--source runner.hook-deny", c[0])
        self.assertIn("--retry-s 0", c[0])
        self.assertIn("card-1", c[0])

    def test_one_raise_per_task(self):
        rows = self.j(D(4), D(3, task="card-2"))
        self.assertEqual(self.run_s(rows, raise_=True), 1)
        self.assertEqual(len(self.calls()), 2)

    def test_bad_input(self):
        self.assertEqual(self.run_s(env=False), 1)
        self.assertEqual(self.run_s(), 1)  # file missing
        self.assertEqual(self.run_s("not json"), 1)
        self.assertEqual(self.run_s('{"denials": [{"task": "a"}]}'), 1)
        self.assertEqual(self.run_s('{"denials": 5}'), 1)
        self.assertEqual(self.run_s(self.j(D("3"))), 1)
        self.assertEqual(self.run_s(self.j(D(True))), 1)
        self.assertEqual(self.calls(), [])


if __name__ == "__main__":
    unittest.main()
