#!/usr/bin/python3 -I
"""List every scheduled job (systemd timers and the clock's
user-jobs lanes, #2645), grouped by period.

Reads `systemctl [--user] list-timers --all -o json` and one
`systemctl show` per scope for periods and results. Failed jobs
come first. Output fits 38 columns (phone).

Usage: list-scheduled-jobs.py [--json] [--check-repo DIR]
  --json        machine output (for the app's Schedule page):
                jobs + raw timer specs + expanded run times
                + past runs and gaps from the journal
  --from EPOCH  with --json: expand runs from this time (tests)
  --check-repo  also list repo *.timer files not installed
Env: SYSTEMCTL (default systemctl),
     SYSTEMD_ANALYZE (default systemd-analyze),
     JOURNALCTL (default journalctl),
     HEALTH_RUNNER (default ../health-checks/
       run-health-checks.py; its --list fills
       the run-health-checks row, #536),
     CLOCK_DIR (default ../../clock: its lanes
       user-jobs.d, user-jobs-fast.d are read
       with jobs.py --list-jobs, #2645).
Exit 0 ok, 1 a repo timer is missing, 2 error.
Plan: wiki/plans/schedule-view.md (#193),
  wiki/plans/schedule-calendar-view.md (#237 steps 0-1, 3)
"""
import bisect, calendar, datetime, glob, json, math, os, re
import subprocess, sys, textwrap, threading, time

SYSTEMCTL = os.environ.get("SYSTEMCTL", "systemctl")
ANALYZE = os.environ.get("SYSTEMD_ANALYZE", "systemd-analyze")
JOURNALCTL = os.environ.get("JOURNALCTL", "journalctl")
HEALTH_JOB = "run-health-checks"  # its checks go under its row
HEALTH_RUNNER = os.environ.get("HEALTH_RUNNER") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..",
    "health-checks", HEALTH_JOB + ".py")
CLOCK_DIR = os.environ.get("CLOCK_DIR") or os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "clock")
# lane dir -> seconds per tick (its README: 15 min, 1 min)
LANES = (("user-jobs.d", 900), ("user-jobs-fast.d", 60))
UNITS = {"us": 1e-6, "ms": 1e-3, "s": 1, "sec": 1, "min": 60,
         "h": 3600, "d": 86400, "w": 604800, "month": 2629800,
         "y": 31557600}
HORIZON = 400 * 86400  # how far ahead runs are expanded
MAX_RUNS = 3000        # per timer spec: caps cost of 1-min jobs
BUDGET = 12            # seconds for all systemd-analyze calls
HISTORY = 3 * 86400    # journal look-back (the 72 h view)
MAX_LINES = 20000      # journal records per scope: caps 1-min jobs
JBUDGET = 8            # seconds for journal reads + due times
SLACK = 90             # s a run may start after its due time
# systemd's journal catalog IDs (systemd.catalog) -> run event
MSG = {"7d4958e842da4a758f6c1cdc7b36dcc5": "start",   # Starting
       "39f53479d3a045ac8e11786248231fbf": "done",    # Finished
       "7ad2d189f7e94e70a38c781354912448": "ok",      # succeeded
       "d9b373ed55a64feb8242e02dbe79a49c": "failed",  # unit failed
       "be02cf6855d2428ba40df7e9d022f03d": "failed"}  # job failed
REPORT_UNIT = "weekly-report.service"  # #2853: its runs get a label
JOB_START = re.compile(r"^([a-z0-9][a-z0-9._-]*): start$")
# #2864: the runner's result line for a job: "NAME: ok" or
# "NAME: FAIL exit N" (run-weekly-report.py)
JOB_END = re.compile(r"^([a-z0-9][a-z0-9._-]*): (ok|FAIL exit (-?\d+))$")
REPORT_NAME = "Report jobs (hourly and weekly)"  # #2864 row name
DAYS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")


def sctl(scope, *args):
    cmd = [SYSTEMCTL] + (["--user"] if scope == "user" else [])
    r = subprocess.run(cmd + list(args), capture_output=True,
                       text=True, stdin=subprocess.DEVNULL,
                       timeout=60)
    if r.returncode:
        raise RuntimeError(" ".join(args[:1]) + ": "
                           + r.stderr.strip()[:200])
    return r.stdout


def blocks(text):
    """`systemctl show` output -> {Id: {key: value}}."""
    out = {}
    for b in text.split("\n\n"):
        d = {}
        for l in b.splitlines():
            if "=" in l:  # Timers* keys repeat: join them
                k, v = l.split("=", 1)
                d[k] = d[k] + " " + v if k in d else v
        if "Id" in d:
            out[d["Id"]] = d
    return out


def seconds(span):
    """'1d 2h', '2min' -> seconds (None if not parsable)."""
    parts = re.findall(r"(\d+(?:\.\d+)?)\s*([a-z]+)", span)
    if not parts or any(u not in UNITS for _, u in parts):
        return None
    t = round(sum(float(n) * UNITS[u] for n, u in parts), 6)
    return int(t) if t == int(t) else t


def period(timer):
    """show block of a timer -> (label, sort seconds)."""
    cal = re.search(r"OnCalendar=([^;]+?) ;",
                    timer.get("TimersCalendar", ""))
    if cal:
        c = cal.group(1).strip()
        m = re.fullmatch(r"(?:(\w{3}) )?\*-\*-\* "
                         r"(\*|\d+):(\d+):\d+", c)
        if m and m.group(2) != "*":
            hm = f"{m.group(2)}:{m.group(3)}"
            if m.group(1) in DAYS:
                return f"weekly {m.group(1)} {hm}", 604800
            if not m.group(1):
                return f"daily {hm}", 86400
        if m and not m.group(1):
            return f"hourly at :{m.group(3)}", 3600
        m = re.fullmatch(r"\*-\*-\* (\*|\d+/\d+|\d+):"
                         r"(\*|\d+/\d+|\d+):\d+", c)
        if m:
            h, mi = m.groups()
            if h == "*" and mi == "*":
                return "every 1min", 60
            if h == "*" and "/" in mi:
                n = int(mi.split("/")[1])
                return f"every {n}min", n * 60
            if "/" in h and mi.isdigit():
                n = int(h.split("/")[1])
                return f"every {n}h", n * 3600
        return "at " + c, 10**9
    mono = re.findall(r"(On\w+)USec=([^;]+?) ;",
                      timer.get("TimersMonotonic", ""))
    rep = [v for k, v in mono if k in ("OnUnitActive",
                                       "OnUnitInactive")]
    if rep:
        return "every " + rep[0].strip(), seconds(rep[0]) or 10**9
    if mono:
        return "once after " + mono[0][1].strip(), 10**9 + 1
    return "unknown", 10**9 + 2


def span0(v):
    """A systemd time span that may be a bare 0 -> seconds, or 0."""
    v = (v or "").strip()
    return 0 if v in ("", "0") else (seconds(v) or 0)


def specs(timer):
    """#237 step 0: the raw timer settings, as systemd shows them."""
    mono = re.findall(r"(On\w+)USec=([^;]+?) ;",
                      timer.get("TimersMonotonic", ""))
    return {"calendar": [c.strip() for c in re.findall(
                r"OnCalendar=(.*?) ; next_elapse",
                timer.get("TimersCalendar", ""))],
            "monotonic": [{"kind": k + "Sec", "text": v.strip(),
                           "secs": seconds(v)} for k, v in mono],
            "persistent": timer.get("Persistent") == "yes",
            "random_sec": span0(timer.get("RandomizedDelayUSec")),
            "accuracy_sec": span0(timer.get("AccuracyUSec"))}


def analyze_runs(spec, base, n):
    """Run times (epoch s) of one OnCalendar spec after `base`, from
    `systemd-analyze calendar` (exact: DST, odd calendars). Raises
    ValueError when it fails or the zone is not readable."""
    r = subprocess.run([ANALYZE, "calendar", f"--base-time=@{base}",
                        f"--iterations={n}", "--", spec],
                       capture_output=True, text=True, timeout=10,
                       stdin=subprocess.DEVNULL)
    if r.returncode:
        raise ValueError("systemd-analyze: " + r.stderr.strip()[:100])
    out, lines = [], r.stdout.splitlines()
    for i, l in enumerate(lines):
        if not re.match(r"\s*(Next elapse|Iteration #\d+): ", l):
            continue
        if i + 1 < len(lines) and "(in UTC):" in lines[i + 1]:
            l = lines[i + 1]
        m = re.search(r"(\d{4})-(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)"
                      r"\S* (\w+)\s*$", l)
        if not m:
            continue  # "never"
        if m.group(7) not in ("UTC", "GMT"):
            raise ValueError("unreadable zone " + m.group(7))
        out.append(calendar.timegm(tuple(map(int, m.groups()[:6]))))
    return out


def expand(job, base, deadline):
    """#237 step 1: run times of one job from `base` over HORIZON.
    -> {runs, complete_until, approx, jitter}. `runs` (sorted epoch
    s) holds every run before `complete_until` (a frequent job is
    cut at MAX_RUNS). approx: runs drift (monotonic, random delay).
    Raises ValueError/OSError/SubprocessError: caller falls back."""
    sp, end = job["specs"], base + HORIZON
    runs, cu = set(), end
    nxt = (job.get("next") or 0) // 10**6
    for c in sp["calendar"]:
        if time.time() > deadline:
            raise ValueError("time budget used up")
        got = analyze_runs(c, base, MAX_RUNS)
        if len(got) == MAX_RUNS:
            cu = min(cu, got[-1])
        runs.update(got)
    reps = [m["secs"] for m in sp["monotonic"]
            if m["kind"] in ("OnUnitActiveSec", "OnUnitInactiveSec")
            and m["secs"]]
    if reps and nxt:  # next + k*secs, drifts with run length
        s = min(reps)
        t = nxt + max(0, math.ceil((base - nxt) / s)) * s
        for k in range(MAX_RUNS):
            runs.add(t)
            t += s
        cu = min(cu, t)
    elif not sp["calendar"] and nxt:  # once per boot / unknown
        runs.add(nxt)
    return {"runs": sorted(t for t in runs if base <= t < cu),
            "complete_until": cu,
            "approx": bool(reps) or sp["random_sec"] > 0,
            "jitter": sp["random_sec"] + sp["accuracy_sec"]}


def expand_all(jobs, base):
    """Adds runs to each job (keyed by the job dict itself, so the
    same name in two scopes stays apart). Failures leave a job
    without `runs`; the app then projects from next + period."""
    deadline = time.time() + BUDGET
    for j in jobs:
        try:
            j.update(expand(j, base, deadline))
        except (ValueError, OSError, subprocess.SubprocessError) as e:
            print(f"runs for {j['scope']}/{j['job']}: {e}",
                  file=sys.stderr)


def journal(scope, units, since, deadline):
    """#237 step 3: one `journalctl -o json` read for a scope ->
    ({unit: [(epoch s, event, result)] oldest first}, cut). Only
    systemd's own start/ok/failed records for `units`. Read newest
    first (-r) and stopped at MAX_LINES or `deadline`: cut=True
    then, and the oldest records are the ones dropped."""
    user = scope == "user"
    field = "USER_UNIT" if user else "UNIT"
    cmd = ([JOURNALCTL] + (["--user"] if user else [])
           + [f"--since=@{since}", "-r", "-o", "json", "--no-pager",
              "--output-fields=MESSAGE_ID,UNIT,USER_UNIT,"
              "UNIT_RESULT,JOB_RESULT"]
           + ["MESSAGE_ID=" + m for m in MSG]
           + [f"{field}={u}" for u in units]
           # system: only PID 1 (any user can log a fake UNIT=)
           + ([] if user else ["_PID=1"]))
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL,
                         stdin=subprocess.DEVNULL, text=True)
    timer = threading.Timer(max(0, deadline - time.time()), p.kill)
    timer.start()
    out, n, cut = {}, 0, False
    try:
        for line in p.stdout:
            if n >= MAX_LINES:
                cut = True
                break
            n += 1
            try:
                r = json.loads(line)
                ev = MSG[r["MESSAGE_ID"]]
                t = int(r["__REALTIME_TIMESTAMP"]) // 10**6
            except (ValueError, KeyError, TypeError):
                continue
            res = r.get("UNIT_RESULT") or r.get("JOB_RESULT") or ""
            if ev == "done":  # oneshot ends; simple: has started
                ev = "ok" if res == "done" else "failed"
            out.setdefault(r.get(field), []).append((t, ev, res))
    finally:
        timer.cancel()
        p.kill()
        p.wait()
    cut = cut or time.time() >= deadline
    return {u: v[::-1] for u, v in out.items()}, cut


def runs_of(events):
    """[(t, event, result)] oldest first -> [{at, ok, result, end}]:
    one run per start; ok and end None while no end record is seen
    (running, or the record is past the cut). end: the time of the
    run's last ok or failed record (#2877). Ends before any start
    skip. A later failure beats ok (a simple service's "Started")."""
    runs = []
    for t, ev, res in events:
        if ev == "start":
            runs.append({"at": t, "ok": None, "result": "",
                         "end": None})
        elif runs and ev == "failed":
            runs[-1].update(ok=False, result=res or "failed", end=t)
        elif runs and ev == "ok":
            if runs[-1]["ok"] is None:
                runs[-1].update(ok=True, result="success")
            runs[-1]["end"] = t
    return runs


def report_label(starts, since, deadline):
    """#2853, #2864: the weekly-report unit runs many jobs (hourly
    usage report, weekly ones). Reads the unit's stdout lines
    "NAME: start", "NAME: ok", "NAME: FAIL exit N" (user journal) ->
    {run start: (label, jobs)}. label: REPORT_NAME, or "Report jobs
    (none due)" for a run that started no job. jobs: [{name, result
    (ok, failed, running = start with no result line yet), exit (N or
    None)}] in run order. A line belongs to the last run started at
    or before it. `starts`: run start epochs, any order."""
    cmd = [JOURNALCTL, "--user", f"--since=@{since}", "-o", "json",
           "--no-pager", "--output-fields=MESSAGE,_SYSTEMD_USER_UNIT",
           f"_SYSTEMD_USER_UNIT={REPORT_UNIT}"]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL,
                         stdin=subprocess.DEVNULL, text=True)
    timer = threading.Timer(max(0, deadline - time.time()), p.kill)
    timer.start()
    starts, jobs, n = sorted(starts), {}, 0
    try:
        for line in p.stdout:
            n += 1
            if n > MAX_LINES:
                break
            try:
                r = json.loads(line)
                t = int(r["__REALTIME_TIMESTAMP"]) // 10**6
                msg = r["MESSAGE"]
                st, end = JOB_START.match(msg), JOB_END.match(msg)
                ok = r.get("_SYSTEMD_USER_UNIT") == REPORT_UNIT
            except (ValueError, KeyError, TypeError):
                continue
            i = bisect.bisect_right(starts, t) - 1
            if not ok or i < 0:
                continue
            run = jobs.setdefault(starts[i], [])
            if st:
                run.append({"name": st.group(1), "result": "running",
                            "exit": None})
            elif end:  # the newest still-running job of that name
                for j in reversed(run):
                    if j["name"] == end.group(1) and j["result"] == "running":
                        bad = end.group(3) is not None
                        j.update(result="failed" if bad else "ok",
                                 exit=int(end.group(3)) if bad else 0)
                        break
    finally:
        timer.cancel()
        p.kill()
        p.wait()
    out = {}
    for t in starts:
        js = jobs.get(t, [])
        out[t] = (REPORT_NAME if js else "Report jobs (none due)", js)
    return out


def gaps(job, runs, now, deadline):
    """Due times (OnCalendar, from systemd-analyze) with no start
    within SLACK + jitter after them. `runs`: from runs_of. A due
    time inside a run (started at or before it, ended after it - 5 s)
    is no gap: systemd does not start a unit that is still active
    (#2877). A run with no end yet covers only as the newest run, so
    an old run whose end was lost hides nothing. Checked only from the first
    start seen (before it, the timer or the journal may not have
    existed) up to now - tolerance. Persistent timers: a later run
    is the catch-up, so only due times after the last run count.
    Monotonic timers drift with run length: never checked."""
    sp = job["specs"]
    starts = [r["at"] for r in runs]
    if not sp["calendar"] or sp["monotonic"] or not starts:
        return []
    tol = SLACK + sp["random_sec"] + sp["accuracy_sec"]
    base = starts[0] - 1
    if job["secs"] < 10**9:  # at most MAX_RUNS due times
        base = max(base, now - (MAX_RUNS - 1) * job["secs"])
    due = set()
    for c in sp["calendar"]:
        if time.time() > deadline:
            raise ValueError("time budget used up")
        due.update(analyze_runs(c, base, MAX_RUNS))
    out = []
    for d in sorted(x for x in due if x < now - tol):
        if sp["persistent"] and starts[-1] >= d:
            continue  # caught up (or ran) later: not missed
        k = bisect.bisect_right(starts, d) - 1  # last start <= d
        if k >= 0 and (runs[k]["end"] is None and k == len(runs) - 1
                       or (runs[k]["end"] or 0) > d - 5):
            continue  # still running at d: systemd skips it
        i = bisect.bisect_left(starts, d - 5)  # clocks differ a bit
        if i == len(starts) or starts[i] > d + tol:
            out.append(d)
    return out


def history(jobs, now):
    """#237 step 3: adds `history` (past runs) and `gaps` (due runs
    not in the journal) to each job. -> {since, cut: [scopes]}.
    A journal error leaves the scope's jobs without the keys."""
    since, deadline = now - HISTORY, time.time() + JBUDGET
    info = {"since": since, "cut": []}
    for scope in ("user", "system"):
        mine = [j for j in jobs if j["scope"] == scope]
        if not mine:
            continue
        try:
            ev, cut = journal(scope, sorted({j["unit"] for j in mine}),
                              since, deadline)
        except (OSError, subprocess.SubprocessError) as e:
            print(f"journal {scope}: {e}", file=sys.stderr)
            continue
        if cut:
            info["cut"].append(scope)
        for j in mine:
            j["history"] = runs_of(ev.get(j["unit"], []))
            if scope == "user" and j["unit"] == REPORT_UNIT:
                try:
                    lab = report_label([r["at"] for r in j["history"]],
                                       since, deadline)
                    for r in j["history"]:
                        r["label"], r["jobs"] = lab[r["at"]]
                except (OSError, subprocess.SubprocessError) as e:
                    print(f"report jobs: {e}", file=sys.stderr)
            try:
                j["gaps"] = gaps(j, j["history"], now, deadline)
            except (ValueError, OSError,
                    subprocess.SubprocessError) as e:
                print(f"gaps for {scope}/{j['job']}: {e}",
                      file=sys.stderr)
    return info


def at_minute(every, slot, off=None):
    """('15m', 10) -> ':10': the first local minute of the hour the
    check runs at (for periods that divide an hour or are whole
    hours). The runner counts slots in minutes since the epoch
    (UTC), so `off` (local UTC offset in minutes) shifts it; it
    matters only in zones like +05:30. Other periods -> 'slot N'."""
    m = re.fullmatch(r"(\d+)([mh])", every)
    p = int(m.group(1)) * (60 if m.group(2) == "h" else 1) if m else 0
    if p and (60 % p == 0 or p % 60 == 0):
        if off is None:
            off = time.localtime().tm_gmtoff // 60
        return f":{(slot + off) % min(p, 60):02d}"
    return f"slot {slot}"


def health_checks():
    """#536 (health plan step 9): `run-health-checks.py --list` ->
    ([{name, every, slot, at}], error or ""). rc 2 = manifest errors
    (the valid lines still listed). Any other failure: no checks,
    the error says why; the rest of the view is unaffected."""
    try:
        r = subprocess.run([sys.executable, "-I", HEALTH_RUNNER,
                            "--list"], capture_output=True, text=True,
                           timeout=20, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError) as e:
        return [], f"--list failed: {e}"[:120]
    checks = []
    for l in r.stdout.splitlines():
        m = re.match(r"(\S+)\s+every\s+(\S+)\s+slot\s+(\d+)", l)
        if m:
            checks.append({"name": m.group(1), "every": m.group(2),
                           "slot": int(m.group(3)),
                           "at": at_minute(m.group(2),
                                           int(m.group(3)))})
    if r.returncode not in (0, 2) or (r.returncode and not checks):
        why = (r.stderr.strip().splitlines() or [""])[-1]
        return [], f"--list failed (rc {r.returncode}) {why}"[:120]
    if r.returncode == 2:
        return checks, "checks.conf has bad lines (see --list)"
    if not checks:
        return [], "--list printed no checks"
    return checks, ""


def add_checks(jobs):
    """Puts `checks` and `checks_error` on the run-health-checks
    job (a user timer first, else the clock lane row, #2645).
    No such job: --list is not run."""
    for j in sorted(jobs, key=lambda j: j["scope"] != "user"):
        if j["job"] == HEALTH_JOB and j["scope"] in ("user",
                                                     "clock"):
            j["checks"], j["checks_error"] = health_checks()
            return  # one row: the timer if both exist


def lane_next(at, tz, now):
    """Next HH:MM in tz (None: system zone) -> epoch s."""
    from zoneinfo import ZoneInfo
    z = ZoneInfo(tz) if tz else None
    loc = datetime.datetime.fromtimestamp(now, z)
    h, m = map(int, at.split(":"))
    t = loc.replace(hour=h, minute=m, second=0, microsecond=0)
    if t.timestamp() <= now:
        t = (loc + datetime.timedelta(days=1)).replace(
            hour=h, minute=m, second=0, microsecond=0)
    return int(t.timestamp())


def lane_jobs(now=None):
    """#2645: one row per job in the clock's user lanes, from
    `jobs.py --list-jobs` (the clock's own manifest reader). The
    clock keeps no next run, so `next` is a guess (now + period,
    or the next HH:MM): approx. A lane that fails to list is
    skipped with one stderr line."""
    now = int(now or time.time())
    out = []
    for lane, tick in LANES:
        d = os.path.join(CLOCK_DIR, lane)
        if not os.path.isdir(d):
            continue
        try:
            r = subprocess.run(
                [sys.executable, "-I", os.path.join(CLOCK_DIR,
                 "jobs.py"), "--list-jobs"], capture_output=True,
                text=True, timeout=20, stdin=subprocess.DEVNULL,
                env=dict(os.environ, CLOCK_JOBS_DIR=d))
        except (OSError, subprocess.SubprocessError) as e:
            print(f"lane {lane}: {e}", file=sys.stderr)
            continue
        if r.returncode:
            print(f"lane {lane}: rc {r.returncode}", file=sys.stderr)
            continue
        for l in r.stdout.splitlines():
            f = l.split("\t")
            m = re.fullmatch(r"every=(\d+)", f[1]) if len(f) > 2 \
                else None
            a = re.fullmatch(r"at=(\d\d:\d\d)(?: (\S+))?",
                             f[1]) if len(f) > 2 else None
            if m:
                secs = int(m.group(1)) * tick
                label = "every " + (f"{secs // 3600}h" if secs % 3600
                                    == 0 else f"{secs // 60}min")
                nxt = now + secs
            elif a:
                secs, nxt = 86400, lane_next(a.group(1), a.group(2),
                                             now)
                label = f"daily {a.group(1)}" + (
                    f" {a.group(2)}" if a.group(2) else "")
            else:
                continue
            err = f[3][len("ERROR "):] if len(f) > 3 else ""
            out.append({"job": f[0], "unit": f[0], "scope": "clock",
                        "lane": lane, "period": label, "secs": secs,
                        "last": 0, "next": nxt * 10**6,
                        "result": err or "-", "failed": bool(err),
                        "approx": True,
                        "specs": {"calendar": [], "monotonic": [],
                                  "persistent": False,
                                  "random_sec": 0,
                                  "accuracy_sec": 0},
                        "why": ""})
    return out


def when(us):
    if not us:
        return "-"
    t = datetime.datetime.fromtimestamp(us / 1e6)
    return f"{t:%a %H:%M}"


def why(svc, name):
    """#225: the service's Description=, the reason the job runs.
    systemd falls back to the unit name: that says nothing, so ""."""
    d = svc.get("Description", "")
    return "" if d in (name, name[:-len(".service")]) else d


def collect():
    jobs = []
    for scope in ("user", "system"):
        timers = json.loads(sctl(scope, "list-timers", "--all",
                                 "-o", "json") or "[]")
        if not timers:
            continue
        props = ["-p", "Id,TimersCalendar,TimersMonotonic,"
                 "Result,ActiveState,Description,Persistent,"
                 "RandomizedDelayUSec,AccuracyUSec"]
        names = [t["unit"] for t in timers] + \
                [t["activates"] for t in timers]
        info = blocks(sctl(scope, "show", *props, *names))
        for t in timers:
            label, secs = period(info.get(t["unit"], {}))
            svc = info.get(t["activates"], {})
            failed = (svc.get("ActiveState") == "failed" or
                      svc.get("Result", "success") != "success")
            jobs.append({"job": t["unit"][:-len(".timer")],
                         "unit": t["activates"], "scope": scope,
                         "period": label,
                         "secs": secs, "last": t.get("last") or 0,
                         "next": t.get("next") or 0,
                         "result": svc.get("Result", "?"),
                         "failed": failed,
                         "specs": specs(info.get(t["unit"], {})),
                         "why": why(svc, t["activates"])})
    jobs += lane_jobs()
    jobs.sort(key=lambda j: (not j["failed"], j["secs"],
                             j["period"], j["job"]))
    return jobs


def missing(jobs, root):
    """Repo *.timer files not installed. Also sets each user job's
    module: the folder of its .timer file, else of the first *.sh
    (install-*.sh first) naming the job and '.timer' (heredoc)."""
    where = {os.path.basename(f)[:-6]:
             os.path.relpath(os.path.dirname(f), root)
             for f in glob.glob(os.path.join(root, "**", "*.timer"),
                                recursive=True)}
    scripts = []
    for f in sorted(glob.glob(os.path.join(root, "**", "*.sh"),
                              recursive=True),  # installers first
                    key=lambda f: (not os.path.basename(f)
                                   .startswith("install-"), f)):
        if "/tests/" in f:
            continue
        with open(f, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        if ".timer" in text:
            scripts.append((os.path.relpath(os.path.dirname(f),
                                            root), text))
    for j in jobs:
        j["module"] = None
        if j["scope"] != "user":
            continue
        j["module"] = where.get(j["job"]) or next(
            (d for d, t in scripts
             if re.search(r"(?<![\w-])" + re.escape(j["job"])
                          + r"(?![\w-])", t)), None)
    have = {j["job"] for j in jobs}
    return sorted(set(where) - have)


def render(jobs, miss):
    lines, group = [], None
    for j in jobs:
        g = "FAILED" if j["failed"] else j["period"]
        if g != group:
            lines.append(("" if group is None else "\n") + g)
            group = g
        name = j["job"] + {"system": " (sys)", "clock": " (clk)"
                           }.get(j["scope"], "")
        res = j["result"] if j["failed"] else "ok"
        lines.append(f"  {name[:28]:28} {res[:7]}")
        lines.append(f"    last {when(j['last']):9}  "
                     f"next {when(j['next'])}")
        if j.get("checks"):
            lines.append(f"    checks ({len(j['checks'])}):")
            lines += [f"     {c['name'][:20]:20} {c['every'][:4]:>4}"
                      f" {c['at'][:8]}" for c in j["checks"]]
        if j.get("checks_error"):  # 2 lines of 32, then cut
            lines += ["    ! " + x for x in
                      textwrap.wrap(j["checks_error"], 32)[:2]]
    if miss:
        lines.append("\nIN REPO, NOT INSTALLED")
        lines += [f"  {m[:34]}" for m in miss]
    return "\n".join(lines)


def from_arg(a):
    """['1805000000'] -> int, None if bad (not a number, negative,
    more than 10 years ahead)."""
    if len(a) != 1 or not re.fullmatch(r"\d{1,12}", a[0]):
        return None
    t = int(a[0])
    return t if t <= time.time() + 10 * 365 * 86400 else None


def main(argv):
    args = list(argv)
    as_json = "--json" in args
    if as_json:
        args.remove("--json")
    base = int(time.time())
    if as_json and "--from" in args:
        i = args.index("--from")
        base = from_arg(args[i + 1:i + 2])
        del args[i:i + 2]
        if base is None:
            print("error: --from needs seconds since epoch, "
                  "0 to 10 years ahead", file=sys.stderr)
            return 2
    root = None
    if args[:1] == ["--check-repo"] and len(args) == 2:
        root, args = args[1], []
    if args:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    try:
        jobs = collect()
    except (RuntimeError, OSError, ValueError,
            subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    miss = missing(jobs, root) if root else []
    add_checks(jobs)
    if as_json:
        expand_all(jobs, base)
        hist = history(jobs, base)
        print(json.dumps({"jobs": jobs, "missing": miss,
                          "history": hist}))
    else:
        print(render(jobs, miss))
    return 1 if miss else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
