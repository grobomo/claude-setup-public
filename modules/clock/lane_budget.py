"""Clock lane budget (#2566, #2596; moved here by #4966).

Worst tick of a lane: every "every" job plus the "at" jobs of the
busiest 15-min slot. Estimate: sum(timeouts)/PARALLEL + max(timeout),
against the lane's timeout in run-cleanups.sh. lane_level says ok,
warn (over WARN_PCT, the pain signal) or full (the budget test fails).
Used by tests/clock/test_user_jobs_budget.py and the clock job
check-clock-lane-room."""
import datetime, json, os, re
from zoneinfo import ZoneInfo
import jobs

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CLEANUPS = os.path.join(ROOT, "modules/monitoring/cleanups/run-cleanups.sh")
JOBS_D = os.path.join(ROOT, "modules/clock/user-jobs.d")
FAST_D = os.path.join(ROOT, "modules/clock/user-jobs-fast.d")
PARALLEL = 4
# #4966: warn at 90% so the lane is fixed before a PR meets the wall.
WARN_PCT = 90.0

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
    # #4966: pick the slot by the estimate, not by sum: one long job
    # (the max term) can make a small slot the worst tick.
    busiest = max(slots.values(), default=[],
                  key=lambda v: sum(every + v) / PARALLEL + max(every + v))
    ts = every + busiest
    return sum(ts), max(ts, default=0), len(ts)


def budget_line(jobs_dir, limit):
    """(fits, one line with the numbers)."""
    s, mx, n = worst_tick(jobs_dir)
    est = s / PARALLEL + mx
    return est <= limit, (
        "budget: %d jobs, sum %gs, /%d + max %gs = %gs, limit %gs (%.0f%%)"
        % (n, s, PARALLEL, mx, est, limit, 100.0 * est / limit))


def lane_level(jobs_dir, limit):
    """('ok'|'warn'|'full', line). warn = over WARN_PCT, full = over 100%."""
    s, mx, _ = worst_tick(jobs_dir)
    pct = 100.0 * (s / PARALLEL + mx) / limit
    ok, line = budget_line(jobs_dir, limit)
    if not ok:
        return "full", line
    return ("warn" if pct > WARN_PCT else "ok"), line
