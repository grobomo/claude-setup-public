#!/usr/bin/env python3
"""Sensor tool-crash (#2281). usage: python3 -I tests/pain/test_sensor_tool_crash.py
ok, bad and missing input; PAIN_RAISE=1 raises with the RCA's source."""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "tool-crash")


class ToolCrash(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.res = os.path.join(self.d, "result.json")
        self.out = os.path.join(self.d, "raised")
        fake = os.path.join(self.d, "fake-raise")
        with open(fake, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> "%s"\n' % self.out)
        os.chmod(fake, 0o755)
        self.fake = fake

    def run_s(self, body=None, **env):
        if body is not None:
            with open(self.res, "w") as f:
                f.write(body if isinstance(body, str) else json.dumps(body))
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        e.update(env)
        return subprocess.run([SENSOR, "case-1"], env=e, capture_output=True, timeout=30).returncode

    def r(self, tool="tools/route-prs", rc=0, log=""):
        return {"tool": tool, "rc": rc, "log": log}

    def test_ok(self):
        env = {"PAIN_TOOL_RESULT_FILE": self.res}
        self.assertEqual(self.run_s(self.r(), **env), 0)
        self.assertEqual(self.run_s(self.r(tool="tools/other", rc=1), **env), 0)  # not a router tool

    def test_bad(self):
        env = {"PAIN_TOOL_RESULT_FILE": self.res}
        self.assertEqual(self.run_s(self.r(rc=126, log="argument list too long"), **env), 1)
        self.assertEqual(self.run_s(self.r(tool="tools/dispatch-x", log="Traceback (most recent call last):\n"), **env), 1)

    def test_missing_or_bad_input(self):
        self.assertEqual(self.run_s(), 1)  # no env var
        env = {"PAIN_TOOL_RESULT_FILE": os.path.join(self.d, "none")}
        self.assertEqual(self.run_s(**env), 1)
        env = {"PAIN_TOOL_RESULT_FILE": self.res}
        self.assertEqual(self.run_s("not json", **env), 1)
        self.assertEqual(self.run_s({"tool": "tools/route-prs"}, **env), 1)  # no rc

    def test_raise_uses_the_rca_source(self):
        env = {"PAIN_TOOL_RESULT_FILE": self.res, "PAIN_RAISE": "1", "PAIN_CMD": self.fake}
        self.assertEqual(self.run_s(self.r(rc=126), **env), 1)
        self.assertEqual(self.run_s(self.r(tool="tools/route-cards-to-workers", rc=1), **env), 1)
        self.assertEqual(self.run_s(self.r(), **env), 0)  # healthy: no raise
        lines = open(self.out).read().splitlines()
        self.assertEqual(len(lines), 2)
        self.assertIn("--source rca.0018", lines[0])
        self.assertIn("--kind tool_crash", lines[0])
        self.assertIn("--source rca.0020", lines[1])

    def test_no_raise_without_flag(self):
        env = {"PAIN_TOOL_RESULT_FILE": self.res, "PAIN_CMD": self.fake}
        self.assertEqual(self.run_s(self.r(rc=126), **env), 1)
        self.assertFalse(os.path.exists(self.out))


if __name__ == "__main__":
    unittest.main()
