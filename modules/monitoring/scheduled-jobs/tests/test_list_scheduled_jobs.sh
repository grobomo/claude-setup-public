#!/bin/sh
# Tests for list-scheduled-jobs.py (#193): fake systemctl.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import json, os, re, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
S = os.path.join(d, "list-scheduled-jobs.py")
fails = 0
# no real journal in tests: an empty fake (#237 step 3)
open(os.path.join(t, "nojournal"), "w").write("#!/bin/sh\n")
os.chmod(os.path.join(t, "nojournal"), 0o755)
os.environ["JOURNALCTL"] = os.path.join(t, "nojournal")
# no clock lanes here (#2645: tests/test_scheduled_jobs_user_lanes.sh)
os.environ["CLOCK_DIR"] = os.path.join(t, "noclock")

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

US = 1797074568000000
user = [dict(unit=u + ".timer", activates=u + ".service",
             last=US, next=US + 60e6) for u in
        ("wake", "daily", "broken", "quarter", "weekly")]
system = [dict(unit="fstrim.timer", activates="fstrim.service",
               last=0, next=US)]
show = """Id=wake.timer
TimersMonotonic={ OnUnitActiveUSec=2min ; next_elapse=1d }
TimersMonotonic={ OnBootUSec=2min ; next_elapse=2min }

Id=daily.timer
TimersCalendar={ OnCalendar=*-*-* 07:00:00 ; next_elapse=x }

Id=broken.timer
TimersCalendar={ OnCalendar=*-*-* 07:00:00 ; next_elapse=x }

Id=quarter.timer
TimersCalendar={ OnCalendar=*-*-* *:00/15:00 ; next_elapse=x }

Id=weekly.timer
TimersCalendar={ OnCalendar=Mon *-*-* 01:00:00 ; next_elapse=x }

Result=exit-code
Id=broken.service
ActiveState=failed

Id=wake.service
Description=Wake Claude when idle

Id=daily.service
Description=daily.service
"""
for n, v in (("user.json", json.dumps(user)),
             ("system.json", json.dumps(system)),
             ("show", show)):
    open(os.path.join(t, n), "w").write(v)
fake = os.path.join(t, "systemctl")
open(fake, "w").write(f"""#!/bin/sh
[ -e {t}/fail ] && {{ echo nope >&2; exit 1; }}
s=system; [ "$1" = --user ] && {{ s=user; shift; }}
case $1 in
list-timers) cat {t}/$s.json ;;
show) [ $s = user ] && cat {t}/show ;;
esac
exit 0
""")
os.chmod(fake, 0o755)
env = dict(os.environ, SYSTEMCTL=fake,
           HEALTH_RUNNER=os.path.join(t, "hc", "runner.py"))

def run(*a):
    r = subprocess.run([sys.executable, "-I", S, *a], env=env,
                       capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr

rc, out, _ = run()
heads = [l for l in out.splitlines() if l and l[0] != " "]
check("rc 0", rc == 0)
check("failed first, then by period", heads == [
    "FAILED", "every 2min", "every 15min", "daily 07:00",
    "weekly Mon 01:00", "unknown"])
check("failed shows result", "broken" in out and "exit-co" in out)
check("system jobs marked", "fstrim (sys)" in out)
check("never run -> '-'", "last -" in out)
check("38 columns", max(map(len, out.splitlines())) <= 38)
rc, out, _ = run("--json")
j = json.loads(out)
check("json: 6 jobs, failed first", len(j["jobs"]) == 6
      and j["jobs"][0]["job"] == "broken" and j["missing"] == [])
w = {x["job"]: x["why"] for x in j["jobs"]}
check("json: why = Description (#225)",
      w["wake"] == "Wake Claude when idle")
check("json: why empty when Description is the unit name",
      w["daily"] == "" and w["quarter"] == "")
repo = os.path.join(t, "repo", "m")
os.makedirs(repo)
for n in ("wake.timer", "ghost.timer"):
    open(os.path.join(repo, n), "w").write("")
os.makedirs(os.path.join(repo, "q"))
open(os.path.join(repo, "q", "install-q.sh"), "w").write(
    "N=quarter\ncat > $D/$N.timer <<EOF\n")
os.makedirs(os.path.join(repo, "a"))
open(os.path.join(repo, "a", "list.sh"), "w").write(
    "for u in quarter.timer; do :; done\n")
rc, out, _ = run("--check-repo", os.path.join(t, "repo"))
check("repo timer not installed -> rc 1, listed",
      rc == 1 and "NOT INSTALLED\n  ghost" in out)
rc, out, _ = run("--json", "--check-repo", os.path.join(t, "repo"))
check("check-repo: installed ones not listed",
      json.loads(out)["missing"] == ["ghost"])
check("check-repo: module path per user job",
      json.loads(out)["jobs"][1]["module"] == "m")
check("check-repo: timer made by install script -> module",
      [j["module"] for j in json.loads(out)["jobs"]
       if j["job"] == "quarter"] == ["m/q"])
check("bad args -> 2", run("--x")[0] == 2
      and run("--check-repo")[0] == 2)
open(os.path.join(t, "fail"), "w").write("")
rc, _, err = run()
check("systemctl error -> 2", rc == 2 and "nope" in err)
# #237 steps 0-1: raw specs and expanded run times.
import calendar, datetime, shutil, zoneinfo
HAVE = shutil.which("systemd-analyze") is not None
B = calendar.timegm((2027, 3, 13, 12, 0, 0))  # day before spring DST
B2 = calendar.timegm((2027, 11, 6, 12, 0, 0))  # before fall DST
NEXT = B + 5000

def tm(unit, cal=(), mono=(), extra=""):
    l = [f"TimersCalendar={{ OnCalendar={c} ; next_elapse=x }}"
         for c in cal]
    l += [f"TimersMonotonic={{ {k}USec={v} ; next_elapse=1 }}"
          for k, v in mono]
    return f"Id={unit}.timer\n" + "\n".join(l) + "\n" + extra

def fake_dir(name, user, system, show_user, show_sys=""):
    d = os.path.join(t, name)
    os.makedirs(d)
    for n, v in (("user.json", json.dumps(user)),
                 ("system.json", json.dumps(system)),
                 ("show.user", show_user), ("show.system", show_sys)):
        open(os.path.join(d, n), "w").write(v)
    f = os.path.join(d, "systemctl")
    open(f, "w").write(f"""#!/bin/sh
s=system; [ "$1" = --user ] && {{ s=user; shift; }}
case $1 in
list-timers) cat {d}/$s.json ;;
show) cat {d}/show.$s ;;
esac
""")
    os.chmod(f, 0o755)
    return f

def tj(unit, nxt=NEXT):
    return dict(unit=unit + ".timer", activates=unit + ".service",
                last=0, next=nxt * 10**6 if nxt else 0)

def jobs_from(f, *a, tz="America/Chicago"):
    e = dict(os.environ, SYSTEMCTL=f, TZ=tz)
    r = subprocess.run([sys.executable, "-I", S, "--json", *a],
                       env=e, capture_output=True, text=True)
    return r.returncode, (json.loads(r.stdout) if r.stdout else {}), r.stderr

show = "\n".join([
    tm("multi", ["Mon *-*-* 09:00:00", "*-*-* 18:30:00"],
       extra="Persistent=yes\nAccuracyUSec=1min\nRandomizedDelayUSec=5min\n"),
    tm("rep", [], [("OnUnitActive", "15min"), ("OnBoot", "2min")]),
    tm("boot", [], [("OnBoot", "2min")]),
    tm("idle", [], [("OnUnitActive", "1h")]),
    tm("minute", ["*-*-* *:*:00"]),
    tm("bad", ["not a date"]),
    tm("x", ["*-*-* 00:00:00"]),
]) + "\n"
ux = [tj(u) for u in ("multi", "rep", "boot", "minute", "bad", "x")] + [tj("idle", 0)]
f = fake_dir("f1", ux, [tj("x")],
             show.replace("\n\n", "\n").replace("Id=", "\nId="),
             tm("x", ["Sun *-*-* 00:00:00"]))
rc, j, err = jobs_from(f, "--from", str(B))
check("specs: rc 0", rc == 0)
by = {(x["scope"], x["job"]): x for x in j["jobs"]}
m = by[("user", "multi")]["specs"]
check("specs: all OnCalendar lines, flags, jitter",
      m["calendar"] == ["Mon *-*-* 09:00:00", "*-*-* 18:30:00"]
      and m["persistent"] and m["random_sec"] == 300
      and m["accuracy_sec"] == 60)
r = by[("user", "rep")]["specs"]
check("specs: monotonic kept raw", [(k["kind"], k["secs"]) for k in
      r["monotonic"]] == [("OnUnitActiveSec", 900), ("OnBootSec", 120)])
check("duplicate names: keyed by scope, own specs and runs",
      by[("system", "x")]["specs"]["calendar"] == ["Sun *-*-* 00:00:00"]
      and by[("user", "x")]["specs"]["calendar"] == ["*-*-* 00:00:00"]
      and by[("system", "x")]["runs"] != by[("user", "x")]["runs"])
if not HAVE:
    print("skip real systemd-analyze tests (not installed)")
else:
    Z = zoneinfo.ZoneInfo("America/Chicago")
    loc = lambda ts: datetime.datetime.fromtimestamp(ts, Z)
    for base, day in ((B, "03-14"), (B2, "11-07")):
        _, jj, _ = jobs_from(f, "--from", str(base))
        u = [x for x in jj["jobs"] if x["scope"] == "user"
             and x["job"] == "x"][0]
        mid = all((loc(r).hour, loc(r).minute) == (0, 0)
                  for r in u["runs"])
        gap = [b - a for a, b in zip(u["runs"], u["runs"][1:])
               if loc(a).strftime("%m-%d") == day]
        check(f"DST {day}: every run at local 00:00, day is "
              f"{gap[0] // 3600} h", mid and gap[0] in (82800, 90000)
              and len(u["runs"]) > 390)
    mu = by[("user", "multi")]
    check("several OnCalendar lines: union, sorted, in order",
          mu["runs"] == sorted(set(mu["runs"]))
          and {(loc(r).hour, loc(r).minute) for r in mu["runs"]}
          == {(9, 0), (18, 30)} and mu["runs"][0] > B)
    check("Persistent: no extra catch-up run, flag kept",
          mu["specs"]["persistent"] and mu["runs"][0] < B + 86400)
    check("jitter: approx + jitter secs", mu["approx"] is True
          and mu["jitter"] == 360)
    check("exact calendar job is not approx",
          by[("user", "x")]["approx"] is False)
    mi = by[("user", "minute")]
    check("1-min job capped, complete_until marks the cut",
          len(mi["runs"]) == 2999 and
          mi["runs"][-1] + 60 == mi["complete_until"])
    check("bad calendar spec: no runs key, rc 0, logged",
          "runs" not in by[("user", "bad")] and "bad" in err)
check("monotonic: next + k*secs, approx",
      by[("user", "rep")]["runs"][:3] == [NEXT, NEXT + 900, NEXT + 1800]
      and by[("user", "rep")]["approx"] is True)
check("once per boot: its next only, not approx",
      by[("user", "boot")]["runs"] == [NEXT]
      and by[("user", "boot")]["approx"] is False)
check("no next run: empty runs",
      by[("user", "idle")]["runs"] == [])
for bad in ("-1", "abc", "99999999999", ""):
    check(f"bad --from {bad!r} -> 2",
          jobs_from(f, "--from", bad)[0] == 2)
check("--from needs --json", run("--from", "5")[0] == 2)
# #237 step 3: journal history, failed runs, gaps, the cap.
H = 3600
N0 = calendar.timegm((2027, 1, 15, 12, 0, 0))  # a whole hour
NOW = N0 + 1800
jd = os.path.join(t, "jr")
os.makedirs(jd)
ID = {"start": "7d4958e842da4a758f6c1cdc7b36dcc5",
      "ok": "7ad2d189f7e94e70a38c781354912448",
      "fail": "d9b373ed55a64feb8242e02dbe79a49c",
      "done": "39f53479d3a045ac8e11786248231fbf"}

def rec(at, ev, unit, field="USER_UNIT", res=None, job=None):
    r = {"__REALTIME_TIMESTAMP": str(at * 10**6),
         "MESSAGE_ID": ID[ev], field: unit}
    if res:
        r["UNIT_RESULT"] = res
    if job:
        r["JOB_RESULT"] = job
    return json.dumps(r)

def run_ok(at, unit, **k):  # a oneshot's real records: Finished
    return [rec(at, "start", unit, **k),
            rec(at + 5, "done", unit, job="done", **k)]

U = []
for h, s in ((-5, 2), (-4, 3), (-2, 1), (0, 1)):  # -3 missed
    U += run_ok(N0 + h * H + s, "hr.service")
U += [rec(N0 - H + 1, "start", "hr.service"),
      rec(N0 - H + 9, "fail", "hr.service", res="exit-code"),
      rec(N0 - H + 9, "done", "hr.service", job="failed")]
U += [rec(N0 - 3 * H, "start", "mono.service"),  # simple service
      rec(N0 - 3 * H, "done", "mono.service", job="done"),
      rec(N0 - 3 * H + 60, "ok", "mono.service")]
# persistent: down from -4 h to -2 h, one catch-up at -2 h + 25 min,
# then it stops: -1 h and 0 h are real gaps
U += run_ok(N0 - 5 * H + 1, "hp.service")
U += run_ok(N0 - 2 * H + 1500, "hp.service")
# #2877 long runs: A at -5 h never ends (end lost), so -4 h is a
# gap; B runs -3 h .. -1 h + 30 s, covering -2 h and -1 h; 0 h is a
# gap (B ended, no new start)
U.append(rec(N0 - 5 * H + 1, "start", "lr.service"))
U += [rec(N0 - 3 * H + 1, "start", "lr.service"),
      rec(N0 - H + 30, "done", "lr.service", job="done")]
U.append("not json")
Sy = [rec(NOW - 10 - i, "start", "spam.service", field="UNIT")
      for i in range(25000)]  # newest first, like -r
newest = lambda l: -int(json.loads(l)["__REALTIME_TIMESTAMP"]
                        if l[0] == "{" else 0)
for n, v in (("user", sorted(U, key=newest)), ("system", Sy)):
    open(os.path.join(jd, n), "w").write("\n".join(v) + "\n")
fj = os.path.join(jd, "journalctl")
open(fj, "w").write(f"""#!/bin/sh
s=system; [ "$1" = --user ] && s=user
echo "$@" >> {jd}/args.$s
[ -e {jd}/hang ] && {{ head -1 {jd}/$s; exec sleep 60; }}
cat {jd}/$s
""")
fa = os.path.join(jd, "systemd-analyze")  # hourly, in UTC
open(fa, "w").write(f"#!{sys.executable} -I\n" + """
import sys, time
b = int(sys.argv[2].split("@")[1]); n = int(sys.argv[3].split("=")[1])
t = (b // 3600 + 1) * 3600
for i in range(min(n, 500)):
    print("  Next elapse: " + time.strftime(
        "%a %Y-%m-%d %H:%M:%S UTC", time.gmtime(t + i * 3600)))
""")
for x in (fj, fa):
    os.chmod(x, 0o755)
show = "\n".join([
    tm("hr", ["*-*-* *:00:00"]),
    tm("hp", ["*-*-* *:00:00"], extra="Persistent=yes\n"),
    tm("lr", ["*-*-* *:00:00"]),
    tm("mono", [], [("OnUnitActive", "1h")]),
]) + "\n"
f = fake_dir("f3", [tj(u, NOW + 600) for u in ("hr", "hp", "mono", "lr")],
             [tj("spam", NOW + 60)],
             show.replace("\n\n", "\n").replace("Id=", "\nId="),
             tm("spam", [], [("OnUnitActive", "1s")]))

def hist_run():
    e = dict(os.environ, SYSTEMCTL=f, JOURNALCTL=fj,
             SYSTEMD_ANALYZE=fa, TZ="UTC")
    t0 = time.time()
    r = subprocess.run([sys.executable, "-I", S, "--json", "--from",
                        str(NOW)], env=e, capture_output=True,
                       text=True)
    j = json.loads(r.stdout)
    return r.returncode, j, {(x["scope"], x["job"]): x
                             for x in j["jobs"]}, time.time() - t0

import time
rc, j, by, _ = hist_run()
hr, hp = by[("user", "hr")], by[("user", "hp")]
check("history: rc 0, since = from - 3 days",
      rc == 0 and j["history"]["since"] == NOW - 3 * 86400)
check("history: runs oldest first, start time + ok",
      [r["at"] for r in hr["history"]] == [N0 + h * H + s for h, s in
      ((-5, 2), (-4, 3), (-2, 1), (-1, 1), (0, 1))]
      and hr["history"][0] == {"at": N0 - 5 * H + 2, "ok": True,
                               "result": "success",
                               "end": N0 - 5 * H + 7})
check("history: failed run has its result",
      hr["history"][3]["ok"] is False
      and hr["history"][3]["result"] == "exit-code")
check("gap: a due run with no start in the journal",
      hr["gaps"] == [N0 - 3 * H])
check("Persistent: catch-up after downtime is not a gap",
      N0 - 4 * H not in hp["gaps"] and N0 - 3 * H not in hp["gaps"])
check("Persistent: due after its last run is a gap",
      hp["gaps"] == [N0 - H, N0])
check("Started + Deactivated successfully: one ok run",
      by[("user", "mono")]["history"] == [
          {"at": N0 - 3 * H, "ok": True, "result": "success",
           "end": N0 - 3 * H + 60}])
lr = by[("user", "lr")]
check("long run: end = its last ok record, None while unseen",
      [r["end"] for r in lr["history"]] == [None, N0 - H + 30])
check("long run: due times inside a run are not gaps",
      N0 - 2 * H not in lr["gaps"] and N0 - H not in lr["gaps"])
check("long run: due after it ended, no new start, is a gap",
      N0 in lr["gaps"])
check("long run: an older run with no end hides nothing",
      lr["gaps"] == [N0 - 4 * H, N0])
check("monotonic job: history, never gaps",
      len(by[("user", "mono")]["history"]) == 1
      and by[("user", "mono")]["gaps"] == [])
sp = by[("system", "spam")]["history"]
check("cap: 20000 records per scope, newest kept, cut flagged",
      len(sp) == 20000 and sp[-1]["at"] == NOW - 10
      and j["history"]["cut"] == ["system"])
ua = open(os.path.join(jd, "args.user")).read()
sa = open(os.path.join(jd, "args.system")).read()
check("one read per scope, filtered by unit; system only PID 1",
      ua.count("\n") == 1 and sa.count("\n") == 1
      and f"--since=@{NOW - 3 * 86400}" in ua
      and "USER_UNIT=hr.service" in ua and "_PID=1" not in ua
      and "UNIT=spam.service _PID=1" in sa)
open(os.path.join(jd, "hang"), "w").write("")
rc, j, by, secs = hist_run()
check(f"time cap: a hanging journalctl is cut ({secs:.0f} s)",
      rc == 0 and secs < 15 and "user" in j["history"]["cut"]
      and len(by[("user", "hr")]["history"]) <= 1)
os.remove(os.path.join(jd, "hang"))
os.remove(fj)
rc, j, by, _ = hist_run()
check("no journalctl: rc 0, no history keys",
      rc == 0 and "history" not in by[("user", "hr")])
# #536: run-health-checks row lists its checks from --list (fixture).
hc = os.path.join(t, "hc")
os.makedirs(hc)
runner = os.path.join(hc, "runner.py")
open(runner, "w").write(f"""import os, sys
open({hc!r} + "/called", "a").write(" ".join(sys.argv[1:]) + "\\n")
m = open({hc!r} + "/mode").read().strip()
if m == "ok" or m == "bad-line":
    print("disk-memory      every 15m  slot  10  card  fix -")
    print("a-very-long-check-name-here every 3h slot 2 log fix -")
    print("odd              every 7m   slot   4  card  fix -")
if m == "bad-line":
    print("checks.conf line 9: bad EVERY (skipped)", file=sys.stderr)
    sys.exit(2)
if m == "partial":  # crashes after one line
    print("disk-memory      every 15m  slot  10  card  fix -")
    sys.exit(1)
if m == "fail":
    print("Traceback ...", file=sys.stderr)
    print("NameError: boom", file=sys.stderr)
    sys.exit(1)
""")
hjson = [dict(unit="run-health-checks.timer",
              activates="run-health-checks.service",
              last=US, next=US + 60e6),
         dict(unit="wake.timer", activates="wake.service",
              last=US, next=US)]
hshow = ("Id=run-health-checks.timer\nTimersCalendar={ OnCalendar="
         "*-*-* *:*:00 ; next_elapse=x }\n\nId=wake.timer\n"
         "TimersMonotonic={ OnUnitActiveUSec=2min ; next_elapse=1 }\n")
hdir = os.path.join(t, "hsys")
os.makedirs(hdir)
for n, v in (("user.json", json.dumps(hjson)),
             ("system.json", "[]"), ("show", hshow)):
    open(os.path.join(hdir, n), "w").write(v)
hfake = os.path.join(hdir, "systemctl")
open(hfake, "w").write(open(fake).read().replace(t + "/", hdir + "/"))
os.chmod(hfake, 0o755)

def hrun(mode, *a, runner=runner, tz="UTC"):
    open(os.path.join(hc, "mode"), "w").write(mode)
    e = dict(env, SYSTEMCTL=hfake, HEALTH_RUNNER=runner, TZ=tz)
    r = subprocess.run([sys.executable, "-I", S, *a], env=e,
                       capture_output=True, text=True)
    return r.returncode, r.stdout

rc, out = hrun("ok")
check("HC1 health row: checks listed under it, 38 cols",
      rc == 0 and "  run-health-checks            ok\n" in out
      and "    checks (3):\n     disk-memory           15m :10\n"
      in out and "     a-very-long-check-na   3h :02\n" in out
      and "     odd                    7m slot 4\n" in out
      and max(map(len, out.splitlines())) <= 38)
check("HC2 health row: other jobs still listed",
      "every 2min\n  wake " in out)
rc, out = hrun("ok", "--json")
hj = {x["job"]: x for x in json.loads(out)["jobs"]}
check("HC3 json: checks on the health job only",
      hj["run-health-checks"]["checks"][0] == {
          "name": "disk-memory", "every": "15m", "slot": 10,
          "at": ":10"}
      and hj["run-health-checks"]["checks_error"] == ""
      and "checks" not in hj["wake"])
rc, out = hrun("fail")
check("HC4 --list fails: row says so, rest renders, rc 0",
      rc == 0 and "    ! --list failed (rc 1) NameError:" in out
      and "checks (" not in out and "  wake " in out
      and max(map(len, out.splitlines())) <= 38)
rc, out = hrun("partial")
check("HC9 --list crashes after some lines: error, no list",
      "    ! --list failed (rc 1)" in out and "checks (" not in out)
rc, out = hrun("bad-line")
check("HC5 --list rc 2: valid checks shown plus a warning",
      rc == 0 and "checks (3):" in out
      and "    ! checks.conf has bad lines (see" in out)
rc, out = hrun("ok", runner=os.path.join(hc, "gone.py"))
check("HC6 runner missing: row says so, rest renders",
      rc == 0 and "    ! --list failed (rc 2)" in out
      and "  wake " in out)
rc, out = hrun("ok", tz="Asia/Kolkata")  # UTC+05:30, no DST
check("HC8 minute is local: slot 2 of 3h -> :32 at +05:30",
      "   3h :32\n" in out and "  15m :10\n" in out)
os.remove(os.path.join(hc, "called"))
open(os.path.join(hc, "mode"), "w").write("ok")
run()
check("HC7 no health timer: --list not run",
      not os.path.exists(os.path.join(hc, "called")))
# #225: the schedule page shows Description= as the why line,
# so every unit the repo writes needs a real one.
top = os.path.join(d, "..", "..")
bad = []
for root, _, fs in os.walk(top):
    if "/tests" in root:
        continue
    for f in fs:
        if f.endswith((".service", ".sh")):
            x = open(os.path.join(root, f), errors="replace").read()
            for blk in x.split("[Unit]")[1:]:
                m = re.match(r"\s*Description=(\S.*)", blk)
                if not m or m.group(1).strip() in ("", f):
                    bad.append(f)
check("every repo unit has a Description (#225) " + " ".join(bad),
      not bad)
sys.exit(1 if fails else 0)
PY
