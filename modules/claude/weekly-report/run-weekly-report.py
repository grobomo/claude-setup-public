#!/usr/bin/env python3
"""run-weekly-report: the report jobs of weekly-report.timer (#1864).

One timer, one service, one lock (flock in the unit). Each trigger
runs, in turn, every enabled job whose own schedule had a slot since
its last run, so each job keeps its old timer's times. A failed job
never stops the next one; any failure makes the exit 1, so the
unit's OnFailure= fires.

  run-weekly-report             # due jobs
  run-weekly-report --now NAME  # run NAME now (installer first run)
  run-weekly-report --list      # jobs, schedules, commands

Enabled = a file ENABLE_DIR/NAME (the job's installer writes it).
Last run = STATE_DIR/NAME.last (epoch). No stamp yet: write one and
wait for the next slot (no burst of old reports on first install).
Env (tests): WEEKLY_REPORT_ROOT, _ENABLE_DIR, _STATE_DIR, _NOW
(ISO time), _SCOPE=0 (no systemd-run memory cap),
CUTOVER_CMD (switch tool; major-digest is skipped under replies new).
"""
import datetime as dt
import os
import shutil
import subprocess
import sys
from zoneinfo import ZoneInfo

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../tools"))
from atomic_write import write_atomic  # noqa: E402

H = os.path.expanduser("~")
E = os.environ.get
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = E("WEEKLY_REPORT_ROOT", os.path.realpath(HERE + "/../../.."))
ON = E("WEEKLY_REPORT_ENABLE_DIR", H + "/.config/claude-setup/weekly-report.d")
ST = E("WEEKLY_REPORT_STATE_DIR", H + "/.local/state/claude-setup/weekly-report")
CT = "America/Chicago"
DR = ROOT + "/modules/claude/daily-reflection"
SIG = ('[ -n "$SIGNALS_ISSUE" ] && [ "$(date +%u)" = 7 ] || exit 0; '
       'T=$R/tools; L=$($T/report-worker-signals 7) && '
       'exec $T/secretary say "$SIGNALS_ISSUE" "Weekly: $L"')
POST = ('exec /usr/bin/python3 -I "$M/post-daily-reflection.py" '
        '"$S/$(date +%F)" "$REFLECTION_ISSUE"')
# #2230: the trend check over every local user's history (each user's
# own friction-record.timer writes the line at 04:00, before this job).
FRIC = 'exec /usr/bin/python3 -I "$M/friction_trend.py" check --post'
# #2230: weekly, monthly, yearly reflection; the script skips off-days.
def _periodic(level):
    return (False, ["/bin/sh", "-c",
        'D=$(/usr/bin/python3 -I "$M/run-periodic-reflection.py" %s '
        '"$REFLECTION_REPO") || exit 1; [ -n "$D" ] || exit 0; '
        'exec /usr/bin/python3 -I "$M/post-daily-reflection.py" "$D" '
        '"$REFLECTION_ISSUE"' % level])


CAP = ["systemd-run", "--user", "--scope", "--quiet", "-p",
       "MemoryHigh=200M", "-p", "MemoryMax=300M", "-p", "MemorySwapMax=0"]
# name, (tz or None = local, weekdays 1-7 or None, hours), timeout s,
# steps: (may_fail, argv). Same commands as the old units' ExecStart.
JOBS = [
    ("daily-reflection", (CT, None, [5]), 2700, [
        (True, ["/bin/sh", "-c", SIG]),
        (True, ["/bin/sh", "-c", FRIC]),
        (False, ["/usr/bin/python3", "-I", DR + "/run-daily-reflection.py",
                 E("REFLECTION_REPO", "")]),
        (False, ["/bin/sh", "-c", POST])]),
    ("weekly-reflection", (CT, [7], [6]), 2700, [_periodic("weekly")]),
    ("monthly-reflection", (CT, None, [6]), 2700, [_periodic("monthly")]),
    ("yearly-reflection", (CT, None, [6]), 2700, [_periodic("yearly")]),
    ("post-security-digest", (None, None, [7]), 1800, [
        (False, ["/usr/bin/python3", "-I", ROOT +
                 "/modules/monitoring/security-digest/post-security-digest.py"])]),
    ("major-digest", (CT, None, [8, 18]), 600, [
        (False, [ROOT + "/tools/post-major-digest"])]),
    ("weekly-process-note", (CT, [1], [8]), 900, [
        (False, ["/bin/sh", ROOT +
                 "/modules/claude/continuous-work/run-weekly-process-note.sh"])]),
    ("review-rcas", (CT, [7], [9]), 1800, [
        (False, ["/usr/bin/python3", "-I", ROOT +
                 "/modules/monitoring/review-rcas/review-rcas.py"])]),
    # Hourly usage page + weekly-limit alerts (#1948, was claude-usage-report.timer).
    # USAGE_ALERT_TARGET comes from usage-report.env (EnvironmentFile= in the unit).
    ("claude-usage-report", (None, None, list(range(24))), 600, [
        (False, ["/bin/sh", "-c", 'exec /usr/bin/python3 -I "$R"/modules/claude/usage/'
                 'report-claude-usage.py "$HOME"/claude-setup-private/wiki '
                 '--alert "$USAGE_ALERT_TARGET"'])]),
]


def last_slot(now, sched):
    """Newest slot time <= now for (tz, weekdays, hours)."""
    tz, days, hours = sched
    t = now.astimezone(ZoneInfo(tz)) if tz else now.astimezone()
    for back in range(9):
        d = (t - dt.timedelta(days=back)).date()
        if days and d.isoweekday() not in days:
            continue
        for h in sorted(hours, reverse=True):
            s = dt.datetime(d.year, d.month, d.day, h, tzinfo=t.tzinfo)
            if tz:
                s = s.replace(tzinfo=ZoneInfo(tz))
            else:
                s = s.astimezone()
            if s <= t:
                return s
    return None


def load_unit_env():
    """--now: load the unit's EnvironmentFile= files, as systemd
    would (#1864 review). Set values win; a missing file is skipped."""
    try:
        unit = open(os.path.join(HERE, "weekly-report.service")).read()
    except OSError:
        return
    for line in unit.splitlines():
        if not line.startswith("EnvironmentFile="):
            continue
        f = line.split("=", 1)[1].lstrip("-").replace("%h", H)
        try:
            rows = open(f).read().splitlines()
        except OSError:
            continue
        for r in rows:
            r = r.strip()
            if not r or r.startswith("#") or "=" not in r:
                continue
            k, v = r.split("=", 1)
            v = v.strip()
            if len(v) > 1 and v[0] == v[-1] and v[0] in "'\"":
                v = v[1:-1]
            os.environ.setdefault(k.strip(), v)


def replies_new():
    """#3298: the replies switch is new (or retired): the hub reporter
    task major-digest owns the digest. A missing or failing switch
    tool reads as old, so the digest still posts."""
    cut = E("CUTOVER_CMD", ROOT + "/tools/cutover")
    if not os.access(cut, os.X_OK):
        return False
    try:
        return subprocess.run([cut, "is-new", "replies"], env=os.environ,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                              timeout=30).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def run_job(name, timeout, steps):
    if name == "major-digest" and replies_new():
        print(f"{name}: replies switch new: skipped", file=sys.stderr)
        return 0
    env = dict(os.environ, R=ROOT, M=DR, GH=H + "/.local/bin/gh",
               S=H + "/.local/state/claude-setup/reflection")
    for may_fail, argv in steps:
        if (name == "post-security-digest" and E("WEEKLY_REPORT_SCOPE") != "0"
                and shutil.which("systemd-run")):
            argv = CAP + argv  # the old unit's memory cap (#361)
        try:
            rc = subprocess.run(argv, env=env, timeout=timeout).returncode
        except (OSError, subprocess.TimeoutExpired) as e:
            print(f"{name}: {e}", file=sys.stderr)
            rc = 124
        if rc and not may_fail:
            return rc
    return 0


def main(a):
    if a[:1] == ["--list"]:
        for n, s, t, steps in JOBS:
            print(n, s, f"{t}s", *(" ".join(x) for _, x in steps), sep="\t")
        return 0
    now = dt.datetime.fromisoformat(E("WEEKLY_REPORT_NOW")) \
        if E("WEEKLY_REPORT_NOW") else dt.datetime.now().astimezone()
    only = a[1] if a[:1] == ["--now"] and len(a) > 1 else None
    if a and not only:
        print(__doc__, file=sys.stderr)
        return 2
    if only:
        load_unit_env()
    os.makedirs(ST, exist_ok=True)
    bad = []
    for n, sched, timeout, steps in JOBS:
        stamp = os.path.join(ST, n + ".last")
        last = None
        if only:
            if n != only:
                continue
        else:
            if not os.path.exists(os.path.join(ON, n)):
                continue
            try:
                last = float(open(stamp).read().strip())
            except (OSError, ValueError):
                last = None
            slot = last_slot(now, sched)
            if last is not None and (slot is None or slot.timestamp() <= last):
                continue
        write_atomic(stamp, f"{now.timestamp():.0f}\n")  # first: a failure waits a slot
        if last is None and not only:
            print(f"{n}: first run, stamp only")
            continue
        print(f"{n}: start", flush=True)
        rc = run_job(n, timeout, steps)
        print(f"{n}: {'ok' if rc == 0 else f'FAIL exit {rc}'}", flush=True)
        if rc:
            bad.append(n)
    if bad:
        print("FAIL " + " ".join(bad), file=sys.stderr)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
