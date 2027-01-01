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
from zoneinfo import ZoneInfo  # noqa: E402

# #2614: one winter and one summer date; DST moves a zone's UTC slot.
DATES = [datetime.date(2027, 1, 15), datetime.date(2027, 7, 15)]

CLEANUPS = os.path.join(ROOT, "modules/monitoring/cleanups/run-cleanups.sh")
JOBS_D = os.path.join(ROOT, "modules/clock/user-jobs.d")
FAST_D = os.path.join(ROOT, "modules/clock/user-jobs-fast.d")
PARALLEL = 4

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


def gnu_seconds(t):
    """GNU timeout DURATION: N[smhd]."""
    m = re.fullmatch(r"(\d+(?:\.\d+)?)([smhd]?)", t)
    if not m:
        raise ValueError("bad timeout %r" % t)
    return float(m.group(1)) * {"": 1, "s": 1, "m": 60, "h": 3600, "d": 86400}[m.group(2)]


def runner_timeout(path=CLEANUPS, name="clock-user-jobs"):
    with open(path) as f:
        for line in f:
            p = line.split()
            if p and p[0] == name:
                return gnu_seconds(p[2])
    raise AssertionError("no %s line in %s" % (name, path))


def at_manifests(jobs_dir):
    """Names of manifests in jobs_dir that set 'at'."""
    bad = []
    for name in sorted(os.listdir(jobs_dir)):
        if name.endswith(".json"):
            with open(os.path.join(jobs_dir, name)) as f:
                if "at" in json.load(f):
                    bad.append(name)
    return bad


def utc_slot(m, day):
    """(date, hour, quarter) in UTC of job m's 'at' on day. No 'tz' =
    host zone, like jobs._local_now."""
    h, mi = map(int, m["at"].split(":"))
    naive = datetime.datetime(day.year, day.month, day.day, h, mi)
    if m.get("tz"):
        t = naive.replace(tzinfo=ZoneInfo(m["tz"]))
    else:
        t = naive.astimezone()
    u = t.astimezone(datetime.timezone.utc)
    return (day, u.hour, u.minute // 15)


def worst_tick(jobs_dir):
    """(sum, max, n) of timeouts over the worst tick's job set."""
    every, slots = [], {}
    for name in sorted(os.listdir(jobs_dir)):
        if not name.endswith(".json"):
            continue
        with open(os.path.join(jobs_dir, name)) as f:
            m = json.load(f)
        t = float(m.get("timeout", jobs.DEFAULT_TIMEOUT))
        if "at" in m:
            for day in DATES:
                slots.setdefault(utc_slot(m, day), []).append(t)
        else:
            every.append(t)
    busiest = max(slots.values(), key=sum, default=[])
    ts = every + busiest
    return sum(ts), max(ts, default=0), len(ts)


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


def budget_line(jobs_dir, limit):
    """(fits, one line with the numbers)."""
    s, mx, n = worst_tick(jobs_dir)
    est = s / PARALLEL + mx
    return est <= limit, (
        "budget: %d jobs, sum %gs, /%d + max %gs = %gs, limit %gs (%.0f%%)"
        % (n, s, PARALLEL, mx, est, limit, 100.0 * est / limit))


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

    def test_busiest_at_slot_counts(self):
        with tempfile.TemporaryDirectory() as d:
            for i, at in enumerate(["03:00", "03:10", "09:00"]):
                with open(os.path.join(d, "a%d.json" % i), "w") as f:
                    json.dump({"at": at, "timeout": 400}, f)
            self.assertEqual(worst_tick(d), (800, 400, 2))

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
