#!/usr/bin/env python3
"""Sensor ci-failing (#2281). usage: python3 -I tests/pain/test_sensor_ci_failing.py
ok, bad and missing input; PAIN_RAISE=1 raises with the RCA's source."""
import json, os, subprocess, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SENSOR = os.path.join(ROOT, "modules", "pain", "sensors", "ci-failing")


def job(name, branch="main", event="push", conclusion="success", at="2026-12-22T10:00:00Z"):
    return {"name": name, "branch": branch, "event": event, "conclusion": conclusion, "createdAt": at}

T1, T2 = "2026-12-22T20:34:50Z", "2026-12-22T20:40:28Z"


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

    def test_newest_per_branch(self):  # card NG of #1728
        env = {"PAIN_CI_RUNS_FILE": self.runs}
        pr = dict(branch="t", event="pull_request")
        # (a) older failure, newer success on one PR branch -> 0 (either order)
        self.assertEqual(self.run_s([job("lt", conclusion="success", at=T2, **pr),
                                     job("lt", conclusion="failure", at=T1, **pr)], **env), 0)
        self.assertEqual(self.run_s([job("lt", conclusion="failure", at=T1, **pr),
                                     job("lt", conclusion="success", at=T2, **pr)], **env), 0)
        # (b) newer failure after older success -> 1
        self.assertEqual(self.run_s([job("lt", conclusion="success", at=T1, **pr),
                                     job("lt", conclusion="failure", at=T2, **pr)], **env), 1)
        # (c) newest main failure -> 1
        self.assertEqual(self.run_s([job("lt", conclusion="success", at=T1),
                                     job("lt", conclusion="failure", at=T2)], **env), 1)
        # another workflow or branch does not replace the failure
        self.assertEqual(self.run_s([job("lt", conclusion="failure", at=T1, **pr),
                                     job("other", conclusion="success", at=T2, **pr),
                                     job("lt", branch="u", event="pull_request", at=T2)], **env), 1)

    def test_missing_or_bad_input(self):
        self.assertEqual(self.run_s(), 1)
        self.assertEqual(self.run_s(**{"PAIN_CI_RUNS_FILE": os.path.join(self.d, "none")}), 1)
        env = {"PAIN_CI_RUNS_FILE": self.runs}
        self.assertEqual(self.run_s("not json", **env), 1)
        self.assertEqual(self.run_s([{"name": "x"}], **env), 1)
        no_at = job("x"); del no_at["createdAt"]
        self.assertEqual(self.run_s([no_at], **env), 1)  # fail closed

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
