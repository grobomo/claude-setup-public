#!/bin/sh
# Tests for list-scheduled-jobs.py (#193): fake systemctl.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
exec python3 -I - "$D" "$T" <<'PY'
import json, os, re, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
S = os.path.join(d, "list-scheduled-jobs.py")
fails = 0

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
env = dict(os.environ, SYSTEMCTL=fake)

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
