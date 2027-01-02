#!/usr/bin/env python3
"""Tests for modules/clock/jobs.py (#1920): every-N, timeout, failure, held lock."""
import fcntl, json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402
import tick  # noqa: E402


class Hub:
    def __init__(self):
        self.pains = []

    def call(self, method, path, body=None, key=None):
        if path == "/pain":
            self.pains.append((body, key))
        return {}


class T(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.jd = os.path.join(self.d.name, "jobs.d")
        self.sd = os.path.join(self.d.name, "state")
        os.mkdir(self.jd)
        self.hub = Hub()

    def tearDown(self):
        self.d.cleanup()

    def add(self, name, script, **manifest):
        p = os.path.join(self.jd, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + script + "\n")
        os.chmod(p, 0o755)
        if manifest:
            with open(p + ".json", "w") as f:
                json.dump(manifest, f)

    def run_tick(self):
        return jobs.run_due(self.hub, self.jd, self.sd)

    def test_every_n_ticks(self):
        out = os.path.join(self.d.name, "out")
        self.add("j", "echo x >> %s" % out, every=3)
        ran = [self.run_tick().get("j") for _ in range(6)]
        self.assertEqual(ran, [None, None, "ok", None, None, "ok"])
        self.assertEqual(open(out).read().count("x"), 2)

    def test_timeout(self):
        self.add("slow", "sleep 5", timeout=0.3)
        self.add("fast", "true")
        r = self.run_tick()
        self.assertEqual((r["slow"], r["fast"]), ("timeout", "ok"))
        self.assertIn("timed out", self.hub.pains[0][0]["text"])

    def test_failure_pain_and_other_jobs_run(self):
        self.add("a-bad", "echo boom >&2; exit 3")
        self.add("b-good", "true")
        r = self.run_tick()
        self.assertEqual((r["a-bad"], r["b-good"]), ("failed", "ok"))
        body, key = self.hub.pains[0]
        self.assertEqual(body["kind"], "clock-job-failed")
        self.assertIn("boom", body["text"])
        self.assertEqual(key, "clock-job-a-bad-1")

    def test_two_failures_in_a_row_raise_one_repeat_pain(self):
        """#5007: the 2nd failed run in a row adds a clock-job-repeat pain; a good run resets."""
        flag = os.path.join(self.d.name, "bad")
        open(flag, "w").close()
        self.add("j", "[ -e %s ] && exit 1; true" % flag)
        kinds = lambda: [b["kind"] for b, _ in self.hub.pains]
        self.run_tick()
        self.assertEqual(kinds(), ["clock-job-failed"])
        self.run_tick()
        self.assertEqual(kinds(), ["clock-job-failed"] * 2 + ["clock-job-repeat"])
        self.assertEqual(self.hub.pains[-1][0]["fingerprint"], "clock-job-repeat:j")
        os.remove(flag)
        self.assertEqual(self.run_tick()["j"], "ok")
        open(flag, "w").close()
        self.run_tick()  # first failure after a good run: no repeat
        self.assertEqual(kinds().count("clock-job-repeat"), 1)

    def test_lock_held_by_previous_run(self):
        self.add("j", "true")
        os.makedirs(self.sd)
        f = open(os.path.join(self.sd, "j.lock"), "w")
        fcntl.flock(f, fcntl.LOCK_EX)
        try:
            self.assertEqual(self.run_tick()["j"], "locked")
        finally:
            f.close()
        self.assertIn("lock", self.hub.pains[0][0]["text"])
        self.assertEqual(self.run_tick()["j"], "ok")

    def test_bad_manifest_and_unrunnable(self):
        self.add("m", "true")
        open(os.path.join(self.jd, "m.json"), "w").write("{nope")
        self.assertEqual(self.run_tick()["m"], "bad")
        self.assertEqual(len(self.hub.pains), 1)

    def test_pain_failure_does_not_escape(self):
        self.add("j", "exit 1")
        self.hub.call = lambda *a, **k: (_ for _ in ()).throw(tick.HubError("down"))
        self.assertEqual(self.run_tick()["j"], "failed")

    def test_runner_exception_does_not_escape(self):
        self.add("a", "true")
        self.add("b", "true")
        orig = jobs.run_job
        def boom(job, *a):
            if job["name"] == "a":
                raise RuntimeError("x")
            return orig(job, *a)
        jobs.run_job = boom
        try:
            r = self.run_tick()
        finally:
            jobs.run_job = orig
        self.assertEqual((r["a"], r["b"]), ("failed", "ok"))

    def at_tick(self, iso):
        """One tick at a UTC time (#2523)."""
        import datetime
        return jobs.run_due(self.hub, self.jd, self.sd,
                            now=datetime.datetime.fromisoformat(iso + "+00:00")).get("d")

    def test_daily_at(self):
        # 10:00 America/Chicago is 16:00 UTC in December (CST, UTC-6)
        self.add("d", "true", at="10:00", tz="America/Chicago")
        self.assertIsNone(self.at_tick("2026-12-23T15:59"))  # before: skip
        self.assertEqual(self.at_tick("2026-12-23T18:30"), "ok")  # first tick after (missed 16:00)
        self.assertIsNone(self.at_tick("2026-12-23T23:00"))  # same day: skip
        self.assertIsNone(self.at_tick("2026-12-24T05:00"))  # still 23 Dec in Chicago
        self.assertEqual(self.at_tick("2026-12-24T16:00"), "ok")  # next day: run

    def test_daily_failure_still_once(self):
        self.add("d", "exit 1", at="10:00", tz="UTC")
        self.assertEqual(self.at_tick("2026-12-23T10:00"), "failed")
        self.assertIsNone(self.at_tick("2026-12-23T11:00"))

    def test_at_and_every_refused(self):
        self.add("d", "true", at="10:00", every=2)
        self.assertEqual(self.at_tick("2026-12-23T10:00"), "bad")
        self.assertIn("set at or every, not both", self.hub.pains[0][0]["text"])

    def test_bad_at_and_tz_refused(self):
        for m in ({"at": "25:00"}, {"at": "10:00", "tz": "Nowhere/City"}):
            self.add("d", "true", **m)
            self.assertIsNotNone(jobs.list_jobs(self.jd)[0]["error"], m)

    def test_list_jobs_flag(self):
        self.add("j", "true", every=2, timeout=7)
        env = dict(os.environ, CLOCK_JOBS_DIR=self.jd)
        out = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "modules/clock/tick.py"),
                              "--list-jobs"], env=env, capture_output=True, text=True).stdout
        self.assertEqual(out.strip(), "j\tevery=2\ttimeout=7")


if __name__ == "__main__":
    unittest.main()
