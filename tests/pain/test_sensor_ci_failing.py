#!/usr/bin/env python3
"""Sensor ci-failing (#2281). usage: python3 -I tests/pain/test_sensor_ci_failing.py
ok, bad and missing input; PAIN_RAISE=1 raises with the RCA's source."""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "ci-failing")


def job(name, branch="main", event="push", conclusion="success"):
    return {"name": name, "branch": branch, "event": event, "conclusion": conclusion}


class CiFailing(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.d = td.name
        self.runs = os.path.join(self.d, "runs.json")
        self.out = os.path.join(self.d, "raised")
        self.fake = os.path.join(self.d, "fake-raise")
        with open(self.fake, "w") as f:
            f.write('#!/bin/sh\necho "$@" >> "%s"\n' % self.out)
        os.chmod(self.fake, 0o755)

    def run_s(self, body=None, **env):
        if body is not None:
            with open(self.runs, "w") as f:
                f.write(body if isinstance(body, str) else json.dumps(body))
        e = {"PATH": os.environ.get("PATH", "/usr/bin:/bin")}
        e.update(env)
        return subprocess.run([SENSOR, "case-1"], env=e, capture_output=True, timeout=30).returncode

    def test_ok(self):
        env = {"PAIN_CI_RUNS_FILE": self.runs}
        self.assertEqual(self.run_s([job("e2e-log"), job("x", branch="topic", conclusion="failure")], **env), 0)
        self.assertEqual(self.run_s([], **env), 0)

    def test_bad(self):
        env = {"PAIN_CI_RUNS_FILE": self.runs}
        self.assertEqual(self.run_s([job("e2e-log", conclusion="failure")], **env), 1)  # main
        self.assertEqual(self.run_s([job("x", branch="t", event="pull_request", conclusion="failure")], **env), 1)  # PR

    def test_missing_or_bad_input(self):
        self.assertEqual(self.run_s(), 1)
        self.assertEqual(self.run_s(**{"PAIN_CI_RUNS_FILE": os.path.join(self.d, "none")}), 1)
        env = {"PAIN_CI_RUNS_FILE": self.runs}
        self.assertEqual(self.run_s("not json", **env), 1)
        self.assertEqual(self.run_s([{"name": "x"}], **env), 1)

    def test_raise_uses_the_rca_source(self):
        env = {"PAIN_CI_RUNS_FILE": self.runs, "PAIN_RAISE": "1", "PAIN_CMD": self.fake}
        jobs = [job(n, conclusion="failure") for n in ("e2e-log", "log-e2e", "comms-app-browser", "screenshot-check", "unknown")]
        self.assertEqual(self.run_s(jobs, **env), 1)
        text = open(self.out).read()
        for rca in ("0002", "0004", "0008", "0012"):
            self.assertIn("--source rca.%s" % rca, text)
        self.assertEqual(len(text.splitlines()), 4)  # unknown job: no raise
        self.assertIn("--kind ci_failing", text)


if __name__ == "__main__":
    unittest.main()
