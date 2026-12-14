#!/bin/sh
# Tests for run-health-checks.py and checks/ (#224): fake clock, fake
# checks, fake card command. No network, no systemd.
# Usage: sh modules/monitoring/health-checks/tests/test_run_health_checks.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
exec python3 -I - "$D" "$T" <<'PY'
import fcntl, json, os, subprocess, sys, time, zlib
d, t = sys.argv[1], sys.argv[2]
R = os.path.join(d, "run-health-checks.py")
fails = 0

def check(name, cond, info=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  " + str(info)))
    fails += not cond

# A sandbox manifest dir with its own checks/.
m = os.path.join(t, "m"); os.makedirs(m + "/checks")
def script(name, body):
    p = os.path.join(m, "checks", name)
    open(p, "w").write("#!/bin/sh\n" + body + "\n"); os.chmod(p, 0o755)
# result of "flaky" is read from a file, so a test can flip it
script("flaky.sh", 'echo "flaky says $(cat %s/res)"; [ "$(cat %s/res)" = ok ]' % (t, t))
script("okay.sh", "echo fine")
script("hang.sh", "sleep 30 & wait")
open(t + "/res", "w").write("ok")
cards = os.path.join(t, "cards")
open(t + "/card", "w").write('#!/bin/sh\n[ ! -e %s/cardfail ] || exit 1\n'
    'printf "%%s|" "$@" >> %s; echo >> %s\n' % (t, cards, cards))
os.chmod(t + "/card", 0o755)
STATE = os.path.join(t, "h.json")

def conf(text):
    open(m + "/checks.conf", "w").write(text)

def run(now_min, *args, timeout="20"):
    env = dict(os.environ, HEALTH_CONF=m + "/checks.conf", HEALTH_STATE=STATE,
               HEALTH_NOW=str(now_min * 60 + 7), HEALTH_CARD_CMD=t + "/card Queued",
               HEALTH_TIMEOUT=timeout)
    p = subprocess.run([sys.executable, "-I", R, *args], env=env,
                       capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout + p.stderr

def ncards():
    return open(cards).read().count("P1 health:") if os.path.exists(cards) else 0

def slot(name, period):
    return zlib.crc32(name.encode()) % period

# 1 stagger: a 15m check runs only on its slot minute, then once per 15.
conf("flaky 15m card flaky.sh\n")
s = slot("flaky", 15); base = 15 * 1000
ran = [mn for mn in range(base, base + 45)
       if "flaky:" in run(mn)[1]]
check("1 never run: waits for its slot, then every 15 min on the slot",
      ran == [base + s, base + s + 15, base + s + 30], ran)

# 2 missed minute: the timer skipped the slot -> runs at the next call.
os.remove(STATE)
run(base + s)
rc, out = run(base + s + 15 + 3)
check("2 missed slot: runs at the next call, not 15 min later", "flaky:" in out, out)

# 3 two names that hash to the same minute get different slots.
a = "aa"; b = next(f"x{i}" for i in range(9999) if slot(f"x{i}", 15) == slot(a, 15))
conf(f"{a} 15m log okay.sh\n{b} 15m log okay.sh\n")
rc, out = run(0, "--list")
slots = [l.split()[4] for l in out.splitlines()]
check("3 hash collision: second check moved to the next free minute",
      rc == 0 and len(set(slots)) == 2, out)

# 4 failure opens ONE P1 card; still failing -> no second card;
#   recovery -> logged; failing again -> a new card.
os.remove(STATE); conf("flaky 15m card flaky.sh\n")
open(t + "/res", "w").write("bad")
rc, out = run(base + s)
body = open(cards).read() if os.path.exists(cards) else ""
check("4a fail: one card, title P1, label P1, reason in body",
      ncards() == 1 and "P1 health: flaky failing|" in body
      and "flaky says bad" in body and body.rstrip().endswith("--label|P1|"), body)
run(base + s + 15)
check("4b still failing: no second card", ncards() == 1, ncards())
open(t + "/res", "w").write("ok")
rc, out = run(base + s + 30)
check("4c recovery is logged", "flaky: recovered" in out, out)
open(t + "/res", "w").write("bad")
run(base + s + 45)
check("4d new failure after recovery: new card", ncards() == 2, ncards())

# 5 card command fails -> kept, retried at the next run (even if the
#   check is not due), and opened once only.
os.remove(STATE); os.remove(cards); open(t + "/cardfail", "w").close()
rc, out = run(base + s)
check("5a card failed: said so, no card", ncards() == 0 and "retry next run" in out, out)
os.remove(t + "/cardfail")
run(base + s + 1)
run(base + s + 2)
check("5b retried next minute, opened once", ncards() == 1, ncards())

# 6 log-only check: no card.
os.remove(STATE); os.remove(cards); conf("flaky 15m log flaky.sh\n")
rc, out = run(base + s)
check("6 on-fail log: FAIL in the journal, no card",
      "flaky: FAIL: flaky says bad" in out and ncards() == 0, out)

# 7 a hung check is killed at the timeout (whole group, so its
#   background child cannot hold the pipe open).
os.remove(STATE); conf("hang 1m log hang.sh\n")
t0 = time.time(); rc, out = run(5, timeout="2"); took = time.time() - t0
check("7 hung check: killed at the timeout, marked failed",
      took < 10 and "hang: FAIL: timeout after 2.0 s" in out, (round(took, 1), out))

# 8 lock: a run still going -> this minute is skipped.
conf("okay 1m log okay.sh\n")
with open(STATE + ".lock", "w") as lk:
    fcntl.flock(lk, fcntl.LOCK_EX)
    rc, out = run(6)
check("8 lock held: run skipped, says so", rc == 0 and "still going" in out
      and "okay:" not in out, out)

# 9 bad manifest lines: reported and skipped, good lines still run, exit 2.
conf("okay 1m log okay.sh\nbad 7x log okay.sh\nok2 1m mail okay.sh\n"
     "ok3 1m log ../okay.sh\nok4 1m log missing.sh\nokay 1m log okay.sh\nshort 1m\n")
rc, out = run(7)
check("9 bad lines: each reported, good line still ran, exit 2",
      rc == 2 and "okay: ok" in out and out.count("(skipped)") == 6, out)

# 10 state is valid JSON and drops checks removed from the manifest.
st = json.load(open(STATE))
check("10 state: JSON, only manifest checks kept", set(st) == {"okay"}, st)

# 11 the real manifest parses and every check has its own minute.
env = dict(os.environ); env.pop("HEALTH_CONF", None)
p = subprocess.run([sys.executable, "-I", R, "--list"], capture_output=True, text=True)
check("11 real checks.conf: no errors", p.returncode == 0 and p.stderr == ""
      and len(p.stdout.splitlines()) >= 3, p.stdout + p.stderr)

# 12-14 the check scripts, with fake inputs.
c = os.path.join(d, "checks")
def sh(name, *a, **e):
    p = subprocess.run(["sh", os.path.join(c, name), *a], capture_output=True, text=True,
                       env=dict(os.environ, **e))
    return p.returncode, p.stdout.strip()
open(t + "/mem", "w").write("MemTotal: 1000 kB\nMemFree: 10 kB\nMemAvailable: 50 kB\n")
open(t + "/df", "w").write("#!/bin/sh\necho head\necho x 1 1 1 %s x\n" % "42%")
os.chmod(t + "/df", 0o755)
rc, out = sh("check-disk-and-memory.sh", "90", "90", MEMINFO=t + "/mem", DF=t + "/df")
check("12a memory 95% used > 90: fail", rc == 1 and "memory 95%>90%" in out, out)
open(t + "/df", "w").write("#!/bin/sh\necho head\necho x 1 1 1 %s x\n" % "97%")
rc, out = sh("check-disk-and-memory.sh", "90", "96", MEMINFO=t + "/mem", DF=t + "/df")
check("12b disk 97% > 90, memory under 96: fail on disk only",
      rc == 1 and "disk / 97%>90%" in out and "memory" not in out, out)
open(t + "/load", "w").write("9.0 9.0 3.9 1/100 1\n")
rc, out = sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2")
check("13a 15-min load 3.9 on 2 CPUs, max 2 each: ok", rc == 0, out)
open(t + "/load", "w").write("1.0 1.0 4.1 1/100 1\n")
rc, out = sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2")
check("13b 15-min load 4.1 > 4: fail", rc == 1 and "load 4.1" in out, out)
open(t + "/snap", "w").close()
os.utime(t + "/snap", (time.time() - 900, time.time() - 900))
rc, out = sh("check-vpn-snapshot.sh", t + "/snap", "600")
check("14a VPN snapshot 15 min old: fail", rc == 1 and "old (max 600s)" in out, out)
rc, out = sh("check-vpn-snapshot.sh", t + "/nope")
check("14b VPN snapshot missing: fail", rc == 1 and "missing" in out, out)

print("---"); print("failed", fails)
sys.exit(1 if fails else 0)
PY
