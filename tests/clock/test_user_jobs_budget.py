#!/usr/bin/env python3
"""#2566: user jobs run side by side (at most CLOCK_PARALLEL, default 4)
and the worst tick fits the clock-user-jobs timeout in run-cleanups.sh.

Worst tick: every "every" job plus the "at" jobs of the busiest 15-min
slot. Estimate: sum(timeouts)/4 + max(timeout) <= the line's timeout.
#2596: the same for user-jobs-fast.d against the clock-user-fast line,
and the fast lane takes only "every" manifests (no "at")."""
import datetime, json, os, re, sys, tempfile, time, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "modules", "clock"))
import jobs  # noqa: E402
# #4966: the budget math lives in lane_budget (the clock job uses it too)
from lane_budget import (  # noqa: E402,F401
    CLEANUPS, DATES, JOBS_D, at_manifests, FAST_D, PARALLEL, WARN_PCT, budget_line,
    gnu_seconds, lane_level, runner_timeout, utc_slot, worst_tick)

# #3052: a fast-lane job may run at most FAST_MAX_TIMEOUT s unless it is
# listed here (manifest name without .json). The list may only shrink:
# do not add a name, make the job a 10 s launcher (see README).
FAST_MAX_TIMEOUT = 10
GRANDFATHERED = {
    "follow-hub-events-to-master-log",
    "forward-browser-log",
}


class NullHub:
    def call(self, *a, **k):
        return {}


def fast_lane_problems(jobs_dir, grandfathered=None):
    """Lines describing fast-lane manifests over FAST_MAX_TIMEOUT that are
    not grandfathered, and grandfathered names with no manifest."""
    gf = GRANDFATHERED if grandfathered is None else grandfathered
    have, bad = set(), []
    for fn in sorted(os.listdir(jobs_dir)):
        if not fn.endswith(".json"):
            continue
        name = fn[:-5]
        have.add(name)
        with open(os.path.join(jobs_dir, fn)) as f:
            t = float(json.load(f).get("timeout", jobs.DEFAULT_TIMEOUT))
        if t > FAST_MAX_TIMEOUT and name not in gf:
            bad.append("%s: timeout %gs > %ds and not in GRANDFATHERED"
                       % (name, t, FAST_MAX_TIMEOUT))
    for name in sorted(set(gf) - have):
        bad.append("%s: in GRANDFATHERED but no manifest; remove it" % name)
    return bad


# #4876: one line, no newline: run-local-tests shows the AssertionError
# line of a failing test cut at 200 chars, and drops stdout.
HINT = " | fix: 10 s launcher (lessons 3955, 2633), not a bigger timeout"


def check_budget(jobs_dir, limit):
    ok, line = budget_line(jobs_dir, limit)
    print(line)
    return ok


def assert_fits(case, jobs_dir, limit):
    ok, line = budget_line(jobs_dir, limit)
    if not ok:
        case.fail(line + HINT)


class Budget(unittest.TestCase):
    def test_real_dir_fits(self):
        assert_fits(self, JOBS_D, runner_timeout())

    def test_timeout_parsed(self):
        self.assertEqual(runner_timeout(), 1500)

    def test_fast_dir_fits(self):
        assert_fits(self, FAST_D, runner_timeout(name="clock-user-fast"))

    def test_fast_timeout_parsed(self):
        self.assertEqual(runner_timeout(name="clock-user-fast"), 360)

    def test_fast_dir_has_no_at(self):
        self.assertEqual(at_manifests(FAST_D), [])

    def test_at_in_fast_fixture_fails(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "x.json"), "w") as f:
                json.dump({"at": "03:00", "timeout": 60}, f)
            with open(os.path.join(d, "y.json"), "w") as f:
                json.dump({"every": 2, "timeout": 60}, f)
            self.assertEqual(at_manifests(d), ["x.json"])

    def test_fast_timeouts_grandfathered(self):
        self.assertEqual(fast_lane_problems(FAST_D), [])

    def test_fast_timeout_11_fails(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "x.json"), "w") as f:
                json.dump({"every": 1, "timeout": 11}, f)
            self.assertEqual(len(fast_lane_problems(d, set())), 1)
            self.assertEqual(fast_lane_problems(d, {"x"}), [])

    def test_route_now_11_not_grandfathered(self):
        # #3066: claude-route-now left the list; 11 s must be reported.
        with tempfile.TemporaryDirectory() as d:
            for n in GRANDFATHERED:
                with open(os.path.join(d, n + ".json"), "w") as f:
                    json.dump({"every": 1, "timeout": 30}, f)
            with open(os.path.join(d, "claude-route-now.json"), "w") as f:
                json.dump({"every": 1, "timeout": 11}, f)
            p = fast_lane_problems(d)
            self.assertEqual(len(p), 1, p)
            self.assertIn("claude-route-now", p[0])

    def test_fast_timeout_10_passes(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "x.json"), "w") as f:
                json.dump({"every": 1, "timeout": 10}, f)
            self.assertEqual(fast_lane_problems(d, set()), [])

    def test_grandfathered_without_manifest_fails(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(len(fast_lane_problems(d, {"gone"})), 1)

    def test_over_budget_fixture_fails(self):
        with tempfile.TemporaryDirectory() as d:
            for i in range(4):
                with open(os.path.join(d, "j%d.json" % i), "w") as f:
                    json.dump({"every": 1, "timeout": 600}, f)
            # 2400/4 + 600 = 1200 > 900
            self.assertFalse(check_budget(d, 900))

    def test_over_budget_message_has_numbers(self):
        # #4876: the failure text carries the numbers and the hint, and
        # fits the 200 chars the runner shows.
        with tempfile.TemporaryDirectory() as d:
            for i in range(4):
                with open(os.path.join(d, "j%d.json" % i), "w") as f:
                    json.dump({"every": 1, "timeout": 600}, f)
            with self.assertRaises(AssertionError) as c:
                assert_fits(self, d, 900)
            m = str(c.exception)
            self.assertIn("4 jobs, sum 2400s", m)
            self.assertIn("limit 900s", m)
            self.assertIn("lessons 3955, 2633", m)
            self.assertLess(len(m) + len("AssertionError: "), 200, m)

    def test_real_dirs_have_room(self):
        # #4966: both lanes stay at or under WARN_PCT, so a PR adding a
        # job has room; over it, move a job or cut a timeout first.
        for d, n in ((JOBS_D, "clock-user-jobs"), (FAST_D, "clock-user-fast")):
            lvl, line = lane_level(d, runner_timeout(name=n))
            self.assertEqual(lvl, "ok", n + " " + line)

    def test_fake_full_lane_warns(self):
        # #4966: 91% -> warn (pain), 100% -> still fits, over -> full.
        with tempfile.TemporaryDirectory() as d:
            for i in range(4):
                with open(os.path.join(d, "j%d.json" % i), "w") as f:
                    json.dump({"every": 1, "timeout": 100}, f)
            # 400/4 + 100 = 200
            self.assertEqual(lane_level(d, 223)[0], "ok")
            self.assertEqual(lane_level(d, 220)[0], "warn")  # 90.9%
            self.assertEqual(lane_level(d, 200)[0], "warn")
            self.assertEqual(lane_level(d, 199)[0], "full")

    def test_busiest_at_slot_counts(self):
        with tempfile.TemporaryDirectory() as d:
            for i, at in enumerate(["03:00", "03:10", "09:00"]):
                with open(os.path.join(d, "a%d.json" % i), "w") as f:
                    json.dump({"at": at, "timeout": 400}, f)
            self.assertEqual(worst_tick(d), (800, 400, 2))

    def test_worst_slot_by_estimate_not_sum(self):
        # #4966: slot A sums more (3 x 100 = 300), slot B has one 250 s
        # job; with an every job of 100 s, A = 400/4+100 = 200, B =
        # 350/4+250 = 337.5, so B is the worst tick.
        with tempfile.TemporaryDirectory() as d:
            ms = {"e": {"every": 1, "timeout": 100},
                  "b": {"at": "09:00", "tz": "UTC", "timeout": 250}}
            for i in range(3):
                ms["a%d" % i] = {"at": "03:00", "tz": "UTC", "timeout": 100}
            for n, m in ms.items():
                with open(os.path.join(d, n + ".json"), "w") as f:
                    json.dump(m, f)
            self.assertEqual(worst_tick(d), (350, 250, 2))

    def test_tz_same_real_time_same_slot(self):
        old = os.environ.get("TZ")
        os.environ["TZ"] = "America/Chicago"
        time.tzset()
        try:
            with tempfile.TemporaryDirectory() as d:
                for n, m in (("a", {"at": "03:00"}),
                             ("b", {"at": "09:00", "tz": "UTC"})):
                    m["timeout"] = 400
                    with open(os.path.join(d, n + ".json"), "w") as f:
                        json.dump(m, f)
                # Chicago 03:00 = 09:00 UTC in winter (CST)
                self.assertEqual(worst_tick(d), (800, 400, 2))
        finally:
            if old is None:
                os.environ.pop("TZ", None)
            else:
                os.environ["TZ"] = old
            time.tzset()


class Parallel(unittest.TestCase):
    def make(self, d):
        jd, out = os.path.join(d, "jobs"), os.path.join(d, "out")
        os.makedirs(jd)
        os.makedirs(out)
        for i in range(4):
            p = os.path.join(jd, "j%d" % i)
            with open(p, "w") as f:
                f.write("#!/bin/sh\ndate +%%s.%%N > %s/j%d.start\nsleep 1\n"
                        "date +%%s.%%N > %s/j%d.end\n" % (out, i, out, i))
            os.chmod(p, 0o755)
        return jd, out

    def spans(self, out):
        r = []
        for i in range(4):
            with open(os.path.join(out, "j%d.start" % i)) as f:
                s = float(f.read())
            with open(os.path.join(out, "j%d.end" % i)) as f:
                r.append((s, float(f.read())))
        return r

    def run_with(self, par):
        with tempfile.TemporaryDirectory() as d:
            jd, out = self.make(d)
            res = jobs.run_due(NullHub(), jd, os.path.join(d, "st"), max_parallel=par)
            self.assertEqual(set(res.values()), {"ok"}, res)
            return self.spans(out)

    def test_four_overlap(self):
        sp = self.run_with(4)
        self.assertLess(max(s for s, _ in sp), min(e for _, e in sp))

    def test_serial_with_one(self):
        sp = sorted(self.run_with(1))
        for (_, e), (s, _) in zip(sp, sp[1:]):
            self.assertGreaterEqual(s, e)

    def test_cli_default_is_four(self):
        old = os.environ.pop("CLOCK_PARALLEL", None)
        try:
            self.assertEqual(jobs.parallel_from_env(), 4)
            os.environ["CLOCK_PARALLEL"] = "x"
            self.assertEqual(jobs.parallel_from_env(), 1)
        finally:
            os.environ.pop("CLOCK_PARALLEL", None)
            if old is not None:
                os.environ["CLOCK_PARALLEL"] = old

    def test_daily_job_stamped_in_pool(self):
        with tempfile.TemporaryDirectory() as d:
            jd, _ = self.make(d)
            with open(os.path.join(jd, "j0.json"), "w") as f:
                json.dump({"at": "00:00", "tz": "UTC"}, f)
            st = os.path.join(d, "st")
            jobs.run_due(NullHub(), jd, st, max_parallel=4)
            self.assertTrue(os.path.exists(os.path.join(st, "j0.day")))


if __name__ == "__main__":
    unittest.main()
