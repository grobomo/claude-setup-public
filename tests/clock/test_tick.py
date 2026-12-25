#!/usr/bin/env python3
"""Unit tests for modules/clock/tick.py (#1762). Fake hub: no sockets, no real time."""
import os, subprocess, sys, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import tick  # noqa: E402


class FakeHub:
    def __init__(self, now, deadlines=(), created=None, down=False):
        self.now, self.down, self.log, self.keys = now, down, [], set()
        self.deadlines = list(deadlines)
        self.created = created if created is not None else {d["id"]: now for d in deadlines}

    def call(self, method, path, body=None, key=None):
        if self.down:
            raise tick.HubError("down")
        self.log.append((method, path.split("?")[0], body, key))
        if path == "/time":
            return {"now": self.now}
        if path == "/deadlines":
            return {"deadlines": self.deadlines}
        if path.startswith("/events"):
            return {"events": [{"type": "deadline.created", "at": a, "data": {"deadline_id": i}}
                               for i, a in self.created.items()]}
        return {}

    def sends(self):
        return [x for x in self.log if x[0] == "POST" and x[1] in ("/messages", "/pain")]


def dl(i="d1", due=3600, **kw):
    return dict({"id": i, "due_at": due, "state": "pending", "task_id": "t1"}, **kw)


class TickTest(unittest.TestCase):
    def test_nothing_before_half(self):
        h = FakeHub(1799 - 0, [dl()], {"d1": 0})
        self.assertEqual(tick.tick(h)["crossed"], [])
        self.assertEqual(h.sends(), [])

    def test_thresholds_and_pain_only_at_100(self):
        for now, pcts, pains in ((1800, [50], 0), (2880, [50, 80], 0), (3600, [50, 80, 100], 1), (7200, [50, 80, 100, 200], 1)):
            h = FakeHub(now, [dl()], {"d1": 0})
            self.assertEqual([p for _, p in tick.tick(h)["crossed"]], pcts)
            self.assertEqual(len([s for s in h.sends() if s[1] == "/pain"]), pains)

    def test_every_send_has_a_stable_key(self):
        h = FakeHub(7200, [dl()], {"d1": 0})
        tick.tick(h)
        keys = sorted(s[3] for s in h.sends())
        self.assertEqual(keys, ["deadline-d1-100", "deadline-d1-100-pain", "deadline-d1-200",
                                "deadline-d1-50", "deadline-d1-80"])

    def test_user_message_at_200_only(self):
        h = FakeHub(7200, [dl()], {"d1": 0})
        tick.tick(h)
        self.assertEqual([s[2]["to"] for s in h.sends() if s[1] == "/messages"], ["t1", "t1", "t1", "user"])

    def test_fired_deadline_skipped(self):
        h = FakeHub(7200, [dl(state="fired")], {"d1": 0})
        tick.tick(h)
        self.assertEqual(h.sends(), [])

    def test_bad_deadline_one_pain_no_raise(self):
        for d, c in ((dl(due=None), {"d1": 0}), (dl(due=0), {"d1": 0}), (dl(), {})):
            h = FakeHub(100, [d], c)
            r = tick.tick(h)
            self.assertEqual(r["hub"], "up")
            self.assertEqual([(s[1], s[2]["kind"]) for s in h.sends()], [("/pain", "bad-deadline")])

    def test_hub_down_result_and_mirror_still_runs(self):
        seen = []
        r = tick.tick(FakeHub(0, down=True), mirror=seen.append)
        self.assertEqual(r["hub"], "down")
        self.assertEqual(seen, [r])

    def test_cli_exit_nonzero_when_hub_down(self):
        env = dict(os.environ, HUB_SOCK="/nonexistent/hub.sock")
        r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "modules", "clock", "tick.py")],
                           env=env, capture_output=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn(b'"down"', r.stdout)

    def test_cli_exit_nonzero_without_socket_var(self):
        env = {k: v for k, v in os.environ.items() if k != "HUB_SOCK"}
        r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "modules", "clock", "tick.py")], env=env, capture_output=True)
        self.assertEqual(r.returncode, 1)


class StepLogTest(unittest.TestCase):
    """#2809: one start and one end line, with seconds, per hub call and per job."""

    def test_sleeping_job_and_hub_calls_log_start_and_end(self):
        import io, json, re, tempfile
        import jobs
        d = tempfile.mkdtemp()
        import shutil
        self.addCleanup(shutil.rmtree, d, True)
        jd, sd = os.path.join(d, "jobs"), os.path.join(d, "state")
        os.mkdir(jd); os.mkdir(sd)
        job = os.path.join(jd, "slow")
        with open(job, "w") as f:
            f.write("#!/bin/sh\nsleep 0.3\n")
        os.chmod(job, 0o755)
        with open(job + ".json", "w") as f:
            json.dump({"every": 1, "timeout": 10}, f)
        err = io.StringIO()
        old, sys.stderr = sys.stderr, err
        try:
            hub = tick.StepHub(FakeHub(10), out=err)
            tick.tick(hub)
            jobs.run_due(hub, jd, sd, step=lambda n: tick.step(n, err))
        finally:
            sys.stderr = old
        lines = err.getvalue().splitlines()
        for name in ("hub GET /time", "hub POST /journal", "hub GET /deadlines", "job slow"):
            self.assertIn("tick: start " + name, lines)
            self.assertTrue(any(re.fullmatch(r"tick: end %s \d+\.\d\ds" % re.escape(name), l)
                                for l in lines), (name, lines))
        secs = [float(l.split()[-1][:-1]) for l in lines if l.startswith("tick: end job slow")]
        self.assertGreaterEqual(secs[0], 0.3)

    def test_killed_run_leaves_the_hung_step_start_line_last(self):
        code = ("import sys, time; sys.path.insert(0, sys.argv[1]); import tick\n"
                "with tick.step('hub GET /time'): pass\n"
                "with tick.step('job hang'): time.sleep(60)\n")
        p = subprocess.Popen([sys.executable, "-I", "-c", code, os.path.join(ROOT, "modules", "clock")],
                             stderr=subprocess.PIPE, text=True)
        seen = []
        for line in p.stderr:  # read until the hung step starts, then kill
            seen.append(line.rstrip("\n"))
            if line.startswith("tick: start job hang"):
                break
        p.kill()
        seen += p.stderr.read().splitlines()
        p.wait()
        self.assertEqual(seen[-1], "tick: start job hang")
        self.assertTrue(seen[1].startswith("tick: end hub GET /time "))


if __name__ == "__main__":
    unittest.main()
