#!/bin/sh
# check-timers-overdue.sh [FACTOR] (#520, part of #224): a user timer
# from modules/ whose last trigger is older than FACTOR (default 2)
# times its period has silently stopped. Period = the unit file's
# OnUnitActiveSec or OnCalendar. Never-run, disabled (not listed) or
# not-judgeable timers are skipped, and the output says so. A floor
# of 300 s keeps 30 s timers from failing on systemd's accuracy slack.
# Test hooks: SYSTEMCTL (command), TIMERS_MODULES (dir of .timer
# files), TIMERS_NOW (epoch s).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
export MODS=${TIMERS_MODULES:-$here/../../..}
export FACTOR=${1:-2}
export SCTL=${SYSTEMCTL:-systemctl}
exec python3 -I -c '
import glob, json, os, re, subprocess, sys, time
mods, factor, sctl = os.environ["MODS"], float(os.environ["FACTOR"]), os.environ["SCTL"]
now = float(os.environ.get("TIMERS_NOW") or time.time())
U = {"us": 1e-6, "ms": 1e-3, "s": 1, "sec": 1, "min": 60, "m": 60,
     "h": 3600, "hr": 3600, "d": 86400, "w": 604800}
def span(v):
    p = re.findall(r"(\d+(?:\.\d+)?)\s*([a-z]*)", v.strip())
    if not p or "".join(n + u for n, u in p) != re.sub(r"\s+", "", v):
        return None
    return sum(float(n) * U[u or "s"] for n, u in p) if all((u or "s") in U for _, u in p) else None
def cal(c):
    c = c.strip()
    fixed = {"minutely": 60, "hourly": 3600, "daily": 86400, "weekly": 604800}
    if c in fixed: return fixed[c]
    w = r"(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*"
    m = re.fullmatch(r"(%s(?:(?:,|\.\.)%s)*) +(?:\*-\*-\* )?(\d+:\d+(?::\d+)?(?: [A-Za-z_/]+)?)" % (w, w), c, re.I)
    if m:                                 # weekday list + time (#748)
        D = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
        sel = set()
        for part in m.group(1).lower().split(","):
            ends = [D.index(x[:3]) for x in part.split("..")]
            i = ends[0]
            sel.add(i)
            while len(ends) > 1 and i != ends[1]:    # Sat..Mon wraps
                i = (i + 1) % 7
                sel.add(i)
        s = sorted(sel)                       # largest circular gap
        return max((b - a) % 7 or 7 for a, b in zip(s, s[1:] + s[:1])) * 86400
    c = re.sub(r"^\*-\*-\* ", "", c)
    if re.fullmatch(r"\*:\*(:\*|:00)?", c): return 60
    m = re.fullmatch(r"\*:0*(\d+)/(\d+)(:\d+)?", c)       # every N min
    if m: return int(m.group(2)) * 60
    m = re.fullmatch(r"0*\d+/(\d+):\d+(:\d+)?", c)         # every N h
    if m: return int(m.group(1)) * 3600
    if re.fullmatch(r"\d+:\d+(:\d+)?( [A-Za-z_/]+)?", c): return 86400   # daily at HH:MM
    return None
def period(path):
    txt = open(path).read()
    rep = [span(v) for v in re.findall(r"^OnUnit(?:Inactive|Active)Sec=(.*)$", txt, re.M)]
    cals = [cal(v) for v in re.findall(r"^OnCalendar=(.*)$", txt, re.M)]
    got = rep + cals
    if not got or None in got: return None
    return min(got)
want = {}
for p in glob.glob(mods + "/**/*.timer", recursive=True):
    want[os.path.basename(p)] = p
try:
    out = subprocess.run([sctl, "--user", "list-timers", "--all", "--output=json"],
                         capture_output=True, text=True, timeout=30)
    listed = json.loads(out.stdout or "[]")
    if out.returncode: raise ValueError(out.stderr.strip()[:100])
except (OSError, ValueError, subprocess.SubprocessError) as e:
    print("cannot read user timers: %s" % e); sys.exit(1)
late, ok, skipped = [], 0, []
for t in listed:
    name = t.get("unit", "")
    if name not in want: continue
    last = (t.get("last") or 0) / 1e6
    if last <= 0: skipped.append(name + " never ran"); continue
    per = period(want[name])
    if per is None: skipped.append(name + " period unknown"); continue
    limit = max(factor * per, 300)
    age = now - last
    if age > limit: late.append("%s last ran %ds ago (limit %ds)" % (name, age, limit))
    else: ok += 1
note = "; skipped: " + ", ".join(sorted(skipped)) if skipped else ""
if late:
    print("timers overdue: " + "; ".join(sorted(late)) + note); sys.exit(1)
print("%d timers on time%s" % (ok, note))
' 
