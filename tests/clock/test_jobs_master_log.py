#!/usr/bin/env python3
"""run_job writes job.* events to the master log (#2897, part of #1728);
a missing or broken tools/master-log never fails a job."""
import json, os, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402


class Hub:
    def __init__(self):
        self.pains = []

    def call(self, method, path, body=None, key=None):
        if path == "/pain":
            self.pains.append(body)
        return {}


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.jd = os.path.join(self.d.name, "jobs.d")
        self.sd = os.path.join(self.d.name, "state")
        self.xdg = os.path.join(self.d.name, "xdg")
        os.mkdir(self.jd)
        self.env = dict(os.environ)
        os.environ.pop("MASTER_LOG_DIR", None)
        os.environ.pop("MASTER_LOG_OFF", None)
        os.environ["XDG_STATE_HOME"] = self.xdg
        self.tool = jobs.MASTER_LOG
        self.hub = Hub()

    def tearDown(self):
        jobs.MASTER_LOG = self.tool
        os.environ.clear()
        os.environ.update(self.env)
        self.d.cleanup()

    def add(self, name, script, **manifest):
        p = os.path.join(self.jd, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + script + "\n")
        os.chmod(p, 0o755)
        if manifest:
            with open(p + ".json", "w") as f:
                json.dump(manifest, f)

    def events(self):
        p = os.path.join(self.xdg, "claude-setup", "master-log", "master.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(x) for x in f if x.strip()]

    def kinds(self):
        return [(e["part"], e["kind"], e["subject"], e["level"])
                for e in self.events()]

    def test_ok_failed_and_timeout_events(self):
        self.add("good", "true")
        self.add("bad", "echo boom >&2; exit 3")
        self.add("slow", "sleep 5", timeout=0.3)
        r = jobs.run_due(self.hub, self.jd, self.sd)
        self.assertEqual(r, {"good": "ok", "bad": "failed", "slow": "timeout"})
        k = self.kinds()
        for row in [("jobs", "job.started", "good", 1),
                    ("jobs", "job.done", "good", 1),
                    ("jobs", "job.started", "bad", 1),
                    ("jobs", "job.failed", "bad", 2),
                    ("jobs", "job.started", "slow", 1),
                    ("jobs", "job.failed", "slow", 2)]:
            self.assertIn(row, k)
        self.assertEqual(len(k), 6)
        msgs = {e["subject"]: e["msg"] for e in self.events()
                if e["kind"] == "job.failed"}
        self.assertIn("boom", msgs["bad"])
        self.assertIn("timed out", msgs["slow"])
        done = [e["msg"] for e in self.events() if e["kind"] == "job.done"]
        self.assertRegex(done[0], r"^ok in [0-9.]+ s$")
        self.assertEqual(len(self.hub.pains), 2)  # hub /pain still called

    def test_missing_tool_job_still_ok(self):
        jobs.MASTER_LOG = os.path.join(self.d.name, "no-such-tool")
        self.add("good", "true")
        self.assertEqual(jobs.run_due(self.hub, self.jd, self.sd), {"good": "ok"})
        self.assertEqual(self.events(), [])

    def test_broken_tool_job_still_ok(self):
        for body in ["def add(*a):\n    raise RuntimeError('x')\n",
                     "this is not python(\n",
                     "import sys\nsys.exit(3)\n"]:
            bad = os.path.join(self.d.name, "broken-master-log")
            with open(bad, "w") as f:
                f.write(body)
            jobs.MASTER_LOG = bad
            self.add("good", "true")
            r = jobs.run_job(jobs.list_jobs(self.jd)[0], self.sd, self.hub, 1)
            self.assertEqual(r, "ok", body)
        self.assertEqual(self.hub.pains, [])


if __name__ == "__main__":
    unittest.main()
