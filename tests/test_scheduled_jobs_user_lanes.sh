#!/bin/sh
# #2645: list-scheduled-jobs.py lists the clock's user-jobs
# lanes (fake jobs dir), and puts the health checks on the
# run-health-checks lane row when no such timer exists.
set -eu
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$R" "$T" <<'PY'
import json, os, shutil, subprocess, sys
r, t = sys.argv[1], sys.argv[2]
S = os.path.join(r, "modules/monitoring/scheduled-jobs",
                 "list-scheduled-jobs.py")
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

def sh(path, body):
    open(path, "w").write("#!/bin/sh\n" + body)
    os.chmod(path, 0o755)

# fake clock: the real manifest reader, fake lanes
c = os.path.join(t, "clock")
os.makedirs(c)
shutil.copy(os.path.join(r, "modules/clock/jobs.py"), c)
for lane, jobs in (("user-jobs.d", {
        "slow": {"every": 4, "timeout": 60},
        "daily": {"at": "03:00", "tz": "UTC", "timeout": 60},
        "bad": {"every": 0}}),
        ("user-jobs-fast.d", {
        "run-health-checks": {"every": 1, "timeout": 10},
        "tri": {"every": 3, "timeout": 10}})):
    os.makedirs(os.path.join(c, lane))
    for n, m in jobs.items():
        sh(os.path.join(c, lane, n), "exit 0\n")
        json.dump(m, open(os.path.join(c, lane, n + ".json"), "w"))
# no timers at all; empty journal; fake health runner
sh(os.path.join(t, "systemctl"), 'echo "[]"\n')
sh(os.path.join(t, "journalctl"), "")
open(os.path.join(t, "hc.py"), "w").write(
    'print("disk every 15m slot 3")\n'
    'print("mem every 1h slot 0")\n')
env = dict(os.environ, CLOCK_DIR=c, TZ="UTC",
           SYSTEMCTL=os.path.join(t, "systemctl"),
           JOURNALCTL=os.path.join(t, "journalctl"),
           HEALTH_RUNNER=os.path.join(t, "hc.py"))
p = subprocess.run([sys.executable, "-I", S, "--json"], env=env,
                   capture_output=True, text=True)
check("json rc 0", p.returncode == 0)
d = json.loads(p.stdout or "{}")
got = {j["job"]: j for j in d.get("jobs", [])}
check("each lane job listed", set(got) ==
      {"slow", "daily", "bad", "run-health-checks", "tri"})
want = {"slow": ("every 1h", 3600), "daily": ("daily 03:00 UTC",
        86400), "run-health-checks": ("every 1min", 60),
        "tri": ("every 3min", 180)}
for n, (lab, secs) in want.items():
    j = got.get(n, {})
    check(f"{n}: {lab}", (j.get("period"), j.get("secs"))
          == (lab, secs))
check("lane rows have a next run (app shows them)",
      all(j.get("next") for j in got.values()))
check("bad manifest row is failed", got.get("bad", {})
      .get("failed") is True)
check("rows say their lane", got.get("tri", {}).get("lane")
      == "user-jobs-fast.d")
hc = got.get("run-health-checks", {})
check("checks under run-health-checks (no timer)",
      [x["name"] for x in hc.get("checks", [])] == ["disk", "mem"])
check("no checks on other rows",
      not any(j.get("checks") for n, j in got.items()
              if n != "run-health-checks"))
p = subprocess.run([sys.executable, "-I", S], env=env,
                   capture_output=True, text=True)
check("text view lists lane row", "tri (clk)" in p.stdout)
check("text view lines fit 38", all(len(l) <= 38
      for l in p.stdout.splitlines()))
sys.exit(1 if fails else 0)
PY
