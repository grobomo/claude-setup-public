#!/bin/sh
# Tests for run-health-checks.py and checks/ (#224): fake clock, fake
# checks, fake card command. No network, no systemd.
# Usage: sh modules/monitoring/health-checks/tests/test_run_health_checks.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
python3 -I - "$D" "$T" <<'PY'
import fcntl, json, os, re, subprocess, sys, time, zlib
d, t = sys.argv[1], sys.argv[2]
R = os.path.join(d, "run-health-checks.py")
fails = 0

def check(name, cond, info=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  " + str(info)))
    fails += not cond

# #737: board and comment stubs for every run (never the real board).
# bstub: logs its args; "is-open" exits with the number in file isopen.
open(t + "/bstub", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s/blog; '
    'echo >> %s/blog\n[ "$1" != is-open ] || exit $(cat %s/isopen 2>/dev/null || echo 0)\n' % (t, t, t))
open(t + "/sstub", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s/slog; echo >> %s/slog\n' % (t, t))
for f in ("bstub", "sstub"): os.chmod(t + "/" + f, 0o755)
os.environ["HEALTH_BOARD_CMD"] = t + "/bstub"
os.environ["HEALTH_SAY_CMD"] = t + "/sstub"
os.environ["REPO"] = "o/board"  # #768: never the real board.env
# #865: open-card lookup stub: prints file "found" (JSON), else [];
# exit code from file "findrc". Never the real gh.
open(t + "/fstub", "w").write('#!/bin/sh\n[ ! -e %s/findrc ] || exit $(cat %s/findrc)\n'
    'cat %s/found 2>/dev/null || echo "[]"\n' % (t, t, t))
os.chmod(t + "/fstub", 0o755)
os.environ["HEALTH_FIND_CMD"] = t + "/fstub"

# A sandbox manifest dir with its own checks/.
m = os.path.join(t, "m"); os.makedirs(m + "/checks")
def script(name, body):
    p = os.path.join(m, "checks", name)
    open(p, "w").write("#!/bin/sh\n" + body + "\n"); os.chmod(p, 0o755)
# result of "flaky" is read from a file, so a test can flip it
script("flaky.sh", 'echo "flaky says $(cat %s/res)"; [ "$(cat %s/res)" = ok ]' % (t, t))
script("okay.sh", "echo fine")
script("hang.sh", "sleep 30 & wait")
# #532: a background child, its pid saved, so a test can see it die
script("slow.sh", "sleep 5 & echo $! > %s/slowpid; wait" % t)
script("args.sh", 'echo "args: $*"')
open(t + "/res", "w").write("ok")
cards = os.path.join(t, "cards")
open(t + "/card", "w").write('#!/bin/sh\n[ ! -e %s/cardfail ] || exit 1\n'
    'printf "%%s|" "$@" >> %s; echo "as=$BOARD_AS" >> %s\n' % (t, cards, cards))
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
conf("flaky 15m card - flaky.sh\n")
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
conf(f"{a} 15m log - okay.sh\n{b} 15m log - okay.sh\n")
rc, out = run(0, "--list")
slots = [l.split()[4] for l in out.splitlines()]
check("3 hash collision: second check moved to the next free minute",
      rc == 0 and len(set(slots)) == 2, out)

# 4 failure opens ONE P1 card; still failing -> no second card;
#   recovery -> logged; failing again -> a new card.
os.remove(STATE); conf("flaky 15m card - flaky.sh\n")
open(t + "/res", "w").write("bad")
rc, out = run(base + s)
body = open(cards).read() if os.path.exists(cards) else ""
check("4a fail: one card, title P1, label P1, reason in body",
      ncards() == 1 and "P1 health: flaky failing|" in body
      and "flaky says bad" in body and "--label|P1|--label|this-host|as=" in body, body)
check("4a2 card speaks as [L4 health-checks] via BOARD_AS, body has no tag (#434)",
      "as=L4 health-checks" in body and "|[" not in body, body)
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
os.remove(STATE); os.remove(cards); conf("flaky 15m log - flaky.sh\n")
rc, out = run(base + s)
check("6 on-fail log: FAIL in the journal, no card",
      "flaky: FAIL: flaky says bad" in out and ncards() == 0, out)

# 7 a hung check is killed at the timeout (whole group, so its
#   background child cannot hold the pipe open).
os.remove(STATE); conf("hang 1m log - hang.sh\n")
t0 = time.time(); rc, out = run(5, timeout="2"); took = time.time() - t0
check("7 hung check: killed at the timeout, marked failed",
      took < 10 and "hang: FAIL: timed out after 2 s" in out, (round(took, 1), out))

# 8 lock: a run still going -> this minute is skipped.
conf("okay 1m log - okay.sh\n")
with open(STATE + ".lock", "w") as lk:
    fcntl.flock(lk, fcntl.LOCK_EX)
    rc, out = run(6)
check("8 lock held: run skipped, says so", rc == 0 and "still going" in out
      and "okay:" not in out, out)

# 9 bad manifest lines: reported and skipped, good lines still run, exit 2.
conf("okay 1m log - okay.sh\nbad 7x log - okay.sh\nok2 1m mail - okay.sh\n"
     "ok3 1m log - ../okay.sh\nok4 1m log - missing.sh\nokay 1m log - okay.sh\nshort 1m\n")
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
# 11b #1037: app-pages is on, every 6 h, with TIMEOUT=90.
ap = [l for l in p.stdout.splitlines() if l.split()[:1] == ["app-pages"]]
check("11b app-pages listed: 6h, TIMEOUT=90",
      len(ap) == 1 and "6h" in ap[0] and "90" in ap[0], p.stdout)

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
rc, out = sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2", LOAD_CSV=t + "/a.csv")
check("13a 15-min load 3.9 on 2 CPUs, max 2 each: ok", rc == 0, out)
open(t + "/load", "w").write("1.0 1.0 4.1 1/100 1\n")
rc, out = sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2", LOAD_CSV=t + "/a.csv")
check("13b 15-min load 4.1 > 4: fail", rc == 1 and "load 4.1" in out, out)
# 13c-e cpu-load CSV (#735): row format, header once, no row on read failure.
open(t + "/ps", "w").write("#!/bin/sh\ncat <<'X'\n"
    "claude          claude -p --x\nclaude          /home/u/.local/bin/claude\n"
    "claude          ugrep -G foo\npython3         python3 tools/run-local-tests a b\n"
    "bash            /bin/bash -c source x run-local-tests y\nX\n")
os.chmod(t + "/ps", 0o755)
csv = t + "/load.csv"
open(t + "/load", "w").write("1.5 2.5 3.5 1/100 1\n")
sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2", PS_CMD=t + "/ps", LOAD_CSV=csv, PSI_CPU=t + "/nope")
sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2", PS_CMD=t + "/ps", LOAD_CSV=csv, PSI_CPU=t + "/nope")
rows = open(csv).read().splitlines()
import re
check("13c CSV: header once, row = time,l1,l5,l15,cpus,claude,tests,psi (#735: empty, no file)",
      len(rows) == 3 and rows[0] == "time,load1,load5,load15,cpus,claude,tests,psi_some300"
      and re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ,1\.5,2\.5,3\.5,2,2,1,", rows[1]), str(rows))
rc, out = sh("check-cpu-load.sh", "2", LOADAVG=t + "/nope", NPROC="2", PS_CMD=t + "/ps", LOAD_CSV=csv)
check("13d unreadable loadavg: no new row", len(open(csv).read().splitlines()) == 3, out)
open(t + "/ro", "w").close(); os.chmod(t + "/ro", 0o444)
rc, out = sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2", PS_CMD=t + "/ps", LOAD_CSV=t + "/ro/x")
check("13e unwritable CSV: check result unchanged (ok, rc 0)", rc == 0 and "load 3.5 ok" in out, out)
# 13f 30-day cap (#793): rows over 30 days go, newer stay, header stays.
import datetime
def ago(d): return (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=d)).strftime("%Y-%m-%dT%H:%M:%SZ")
cap = t + "/cap.csv"
open(cap, "w").write("time,load1,load5,load15,cpus,claude,tests\n"
    + ago(45) + ",9,9,9,2,1,0\n" + ago(31) + ",8,8,8,2,1,0\n"
    + ago(29) + ",7,7,7,2,1,0\n" + ago(1) + ",6,6,6,2,1,0\n")
sh("check-cpu-load.sh", "2", LOADAVG=t + "/load", NPROC="2", PS_CMD=t + "/ps", LOAD_CSV=cap)
rows = open(cap).read().splitlines()
check("13f CSV cap: 31+ day rows gone, newer + header + new row stay",
      len(rows) == 4 and rows[0].startswith("time,") and ",7,7,7," in rows[1]
      and ",6,6,6," in rows[2] and ",1.5,2.5,3.5," in rows[3]
      and not [f for f in os.listdir(t) if f.startswith("cap.csv.")], str(rows))
open(t + "/snap", "w").close()
os.utime(t + "/snap", (time.time() - 900, time.time() - 900))
rc, out = sh("check-vpn-snapshot.sh", t + "/snap", "600")
check("14a VPN snapshot 15 min old: fail", rc == 1 and "old (max 600s)" in out, out)
rc, out = sh("check-vpn-snapshot.sh", t + "/nope")
check("14b VPN snapshot missing: fail", rc == 1 and "missing" in out, out)

# 15-20 auto-repair (#245): fake systemctl, fake units dir, fake /proc.
u = os.path.join(t, "units", "mod"); os.makedirs(u)
for f in ("demo.service", "claude-work.service"):
    open(os.path.join(u, f), "w").close()
proc = os.path.join(t, "proc"); os.makedirs(proc)
open(proc + "/uptime", "w").write("1000.0 1.0\n")
sc_log = os.path.join(t, "sc.log")
# show -> $T/unitstate; restart -> check passes if $T/fixworks exists
open(t + "/sc", "w").write('#!/bin/sh\necho "$*" >> %s\n'
    'case "$*" in *show*) cat %s/unitstate;; *" restart "*)\n'
    '  [ -e %s/fixworks ] && echo ok > %s/res;; esac\nexit 0\n' % (sc_log, t, t, t))
os.chmod(t + "/sc", 0o755)
queued = os.path.join(t, "queued")
open(t + "/queue", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s; echo >> %s\n'
                              % (queued, queued))
os.chmod(t + "/queue", 0o755)
# fake git: $T/gitmode = clean (no output) | dirty | error; args logged
git_log = os.path.join(t, "git.log")
open(t + "/git", "w").write('#!/bin/sh\necho "$*" >> %s\nm=$(cat %s/gitmode)\n'
    '[ "$m" = error ] && exit 128\n[ "$m" = dirty ] && echo " M modules/mod/x"\n'
    'exit 0\n' % (git_log, t))
os.chmod(t + "/git", 0o755)
open(t + "/gitmode", "w").write("clean")
notes = os.path.join(t, "notes")
open(t + "/note", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s; echo >> %s\n'
                             % (notes, notes))
os.chmod(t + "/note", 0o755)

def rrun(now_min, proc_root=proc):
    env = dict(os.environ, HEALTH_CONF=m + "/checks.conf", HEALTH_STATE=STATE,
               HEALTH_NOW=str(now_min * 60 + 7), HEALTH_CARD_CMD=t + "/card Queued",
               HEALTH_NOTE_CMD=t + "/note Done", HEALTH_SYSTEMCTL=t + "/sc",
               HEALTH_UNITS_DIR=os.path.join(t, "units"), HEALTH_RECHECK="0",
               HEALTH_QUEUE_CMD=t + "/queue", HEALTH_GIT=t + "/git",
               SHIP_PROC_ROOT=proc_root)
    p = subprocess.run([sys.executable, "-I", R], env=env,
                       capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout + p.stderr

def restarts():
    return open(sc_log).read().count(" restart ") if os.path.exists(sc_log) else 0

def reset(state="failed", works=True):
    for f in (STATE, cards, notes, queued, sc_log, t + "/fixworks"):
        if os.path.exists(f):
            os.remove(f)
    open(t + "/res", "w").write("bad")
    open(t + "/unitstate", "w").write(state + "\n")
    if works:
        open(t + "/fixworks", "w").close()

conf("flaky 1m card restart-unit:demo.service flaky.sh\n")
# 15 restart fixes it: reset-failed then restart, one closed note, no P1.
reset()
rc, out = rrun(100)
log = open(sc_log).read() if os.path.exists(sc_log) else ""
nb = open(notes).read() if os.path.exists(notes) else ""
check("15 fixed: reset-failed + restart once, one Done note, no P1 card",
      restarts() == 1 and "--user reset-failed demo.service" in log
      and ncards() == 0 and nb.startswith("Done|health: flaky fixed by restart|")
      and "|--label|this-host|" in nb
      and json.load(open(STATE))["flaky"]["status"] == "ok", out + log + nb)

# 16 restart does not help: 2 tries, then the P1 card says so.
reset(works=False)
rc, out = rrun(100)
body = open(cards).read() if os.path.exists(cards) else ""
check("16 not fixed: exactly 2 tries, then one P1 card naming the tries",
      restarts() == 2 and ncards() == 1 and "auto-fix tried" in body, out + body)

# 17 hourly cap: 3 tries per check per hour, the 4th is refused.
run_mins = [101, 102]   # 16 used 2 tries at min 100; 101 -> 1 more; 102 -> none
for mn in run_mins:
    rc, out = rrun(mn)
check("17a cap: 3 tries in the hour, then paused", restarts() == 3
      and "auto-fix paused" in out, (restarts(), out))
rc, out = rrun(100 + 61)
check("17b cap: after an hour, tries again", restarts() == 5, restarts())

# 18 unit not failed/inactive (systemd is restarting it) -> hands off.
reset(state="activating")
rc, out = rrun(200)
check("18 unit activating: no restart, P1 card says why",
      restarts() == 0 and ncards() == 1 and "is activating" in open(cards).read(), out)

# 19 a ship is running, or /proc unreadable -> repair waits.
reset()
shp = os.path.join(proc, "4242"); os.makedirs(shp)
open(shp + "/cmdline", "wb").write(b"python3\0/x/tools/ship\0msg\0")
open(shp + "/status", "w").write("Uid:\t%d\t0\t0\t0\n" % os.getuid())
open(shp + "/stat", "w").write("4242 (ship) S" + " 0" * 18 + " 99000 0\n")
rc, out = rrun(300)
check("19a ship running: no restart", restarts() == 0 and "ship is running" in out, out)
import shutil; shutil.rmtree(shp); reset()
rc, out = rrun(300, proc_root=os.path.join(t, "noproc"))
check("19b /proc unreadable: no restart (strict)", restarts() == 0, out)

# 20 FIX rejected at load: unknown action, unit not in modules/, deny list.
conf("a 1m log rm:demo.service okay.sh\nb 1m log restart-unit:nope.service okay.sh\n"
     "c 1m log restart-unit:claude-work.service okay.sh\n"
     "d 1m log restart-unit:demo.service okay.sh\n")
rc, out = rrun(400)
check("20 bad FIX lines: 3 rejected with reasons, good one kept",
      rc == 2 and "bad FIX" in out and "not a .service file" in out
      and "deny list" in out and out.count("(skipped)") == 3, out)

# 20b clean module tree guard (#533): git status --porcelain must be empty.
conf("flaky 1m card restart-unit:demo.service flaky.sh\n")
def gitcase(mode):
    reset(); open(t + "/gitmode", "w").write(mode)
    if os.path.exists(git_log): os.remove(git_log)
    return rrun(100)
rc, out = gitcase("clean")
check("20b clean tree: fix runs, git asked about modules/mod only",
      restarts() == 1 and "-C" in open(git_log).read()
      and "status --porcelain -- modules/mod" in open(git_log).read(), out)
rc, out = gitcase("dirty")
body = open(cards).read() if os.path.exists(cards) else ""
check("20c dirty tree: no restart, P1 card says why",
      restarts() == 0 and ncards() == 1
      and "not fixing demo.service: modules/mod has local changes" in body, out + body)
rc, out = gitcase("error")
body = open(cards).read() if os.path.exists(cards) else ""
check("20d git error: no restart (fail closed), P1 card says why",
      restarts() == 0 and ncards() == 1 and "git status failed" in body, out + body)
os.rename(t + "/git", t + "/git.off")
rc, out = gitcase("clean")
check("20e git not runnable: no restart (fail closed)",
      restarts() == 0 and ncards() == 1, out)
os.rename(t + "/git.off", t + "/git")
# 20f same guard for restart-app (#530): dirty tree -> no restart.
conf("flaky 1m card restart-app:demo.service flaky.sh\n")
reset(state="active"); open(t + "/gitmode", "w").write("dirty")
rc, out = rrun(100)
body = open(cards).read() if os.path.exists(cards) else ""
check("20f restart-app, dirty tree: no restart, P1 card says why",
      restarts() == 0 and ncards() == 1
      and "not fixing demo.service: modules/mod has local changes" in body, out + body)
conf("flaky 1m card restart-unit:demo.service flaky.sh\n")
open(t + "/gitmode", "w").write("clean")

# 21-22 RCA after every fix (#523): id saved + item queued, fixed or not.
conf("flaky 1m card restart-unit:demo.service flaky.sh\n")
reset()
rc, out = rrun(100)
q = open(queued).read() if os.path.exists(queued) else ""
ids = json.load(open(STATE))["flaky"].get("fix_ids", [])
fid = ids[0]["id"] if ids else "?"
check("21 fixed: id saved in health.json, one RCA item queued",
      len(ids) == 1 and re.fullmatch(r"flaky-\d{8}-\d{4}", fid)
      and q.count("write RCA for auto-fix " + fid) == 1
      and "new_fix" not in json.load(open(STATE))["flaky"], (ids, q))
reset(works=False)
rc, out = rrun(100)
q = open(queued).read() if os.path.exists(queued) else ""
ids = json.load(open(STATE))["flaky"].get("fix_ids", [])
check("22 not fixed (2 tries): still ONE id and one item, says NOT fixed",
      len(ids) == 1 and q.count("write RCA") == 1 and "NOT fixed" in q, (ids, q))
reset(state="activating")
rc, out = rrun(100)
check("22b no attempt made: no id, no item",
      not os.path.exists(queued) and "fix_ids" not in json.load(open(STATE))["flaky"], out)

# 23 rca-missing check: fake state + rca dir, fake clock.
C = os.path.join(d, "checks", "check-rca-missing.py")
rd = os.path.join(t, "rca"); os.makedirs(rd)
NOW = 1_800_000_000
def rca(age_h, page=None):
    json.dump({"flaky": {"fix_ids": [dict(id="flaky-X1", t=NOW - age_h * 3600)]}},
              open(STATE, "w"))
    for f in os.listdir(rd): os.remove(os.path.join(rd, f))
    if page is not None: open(os.path.join(rd, "0001-x.md"), "w").write(page)
    p = subprocess.run([sys.executable, "-I", C], capture_output=True, text=True,
                       env=dict(os.environ, HEALTH_STATE=STATE, RCA_DIR=rd, HEALTH_NOW=str(NOW)))
    return p.returncode, p.stdout
rc, o = rca(25)
check("23a 25 h old, no page: fail naming the id", rc == 1 and "flaky-X1" in o, o)
rc, o = rca(25, "# 1: x\nAuto-fix: flaky-X1\n")
check("23b page with the Auto-fix line: ok", rc == 0, o)
rc, o = rca(25, "# 1: x\nAuto-fix: flaky-X10\n")
check("23c page names another id: still fail", rc == 1, o)
rc, o = rca(2)
check("23d 2 h old, no page: ok (inside the 24 h grace)", rc == 0, o)
rc, o = rca(23.9)
check("23e just inside 24 h: ok", rc == 0, o)
os.remove(STATE)
rc, o = subprocess.run([sys.executable, "-I", C], capture_output=True, text=True,
    env=dict(os.environ, HEALTH_STATE=STATE, RCA_DIR=rd)).returncode, ""
check("23f no state file: ok", rc == 0)

# 24-27 restart-app (#530): unit active + port dead -> one restart.
conf("flaky 1m card restart-app:demo.service flaky.sh\n")
reset(state="active")
rc, out = rrun(100)
log = open(sc_log).read(); nb = open(notes).read() if os.path.exists(notes) else ""
q = open(queued).read() if os.path.exists(queued) else ""
check("24 active+fail: ONE restart (no reset-failed), Done note, RCA item",
      restarts() == 1 and "reset-failed" not in log and ncards() == 0
      and nb.startswith("Done|health: flaky fixed") and "write RCA" in q, out + log)
reset(state="active", works=False)
rc, out = rrun(100)
check("25 restart does not help: one try only, then P1 card",
      restarts() == 1 and ncards() == 1 and "auto-fix tried" in open(cards).read(), out)
for st in ("failed", "inactive", "activating"):
    reset(state=st)
    rc, out = rrun(100)
    check("26 unit %s: restart-app does nothing (restart-unit's job)" % st,
          restarts() == 0 and ncards() == 1 and "is " + st in open(cards).read(), out)
reset(state="active", works=False)
for mn in (100, 101, 102, 103):
    rc, out = rrun(mn)
check("27a cap: 3 restarts, 4th refused, P1 card says paused",
      restarts() == 3 and "paused: 3 tries in the last 24 hours" in out, (restarts(), out))
rc, out = rrun(100 + 60 * 5)
check("27b cap is 24 h, not 1 h: still paused after 5 h", restarts() == 3, restarts())
rc, out = rrun(100 + 60 * 25)
check("27c after 24 h: restarts again", restarts() == 4, restarts())
reset(state="active")
shp = os.path.join(proc, "4242"); os.makedirs(shp)
open(shp + "/cmdline", "wb").write(b"python3\0/x/tools/ship\0msg\0")
open(shp + "/status", "w").write("Uid:\t%d\t0\t0\t0\n" % os.getuid())
open(shp + "/stat", "w").write("4242 (ship) S" + " 0" * 18 + " 99000 0\n")
rc, out = rrun(100)
check("27d ship running: no restart-app", restarts() == 0, out)
shutil.rmtree(shp)
conf("a 1m log restart-app:claude-work.service okay.sh\nb 1m log restart-app:nope.service okay.sh\n")
rc, out = rrun(400)
check("27e restart-app: deny list and allow-list apply",
      "deny list" in out and "not a .service file" in out, out)

# 30 run-timer-job (#537): allow-list, deny list, state, cap.
for f in ("jobx.timer", "jobx.service", "post-x.timer", "post-x.service",
          "other.timer", "other.service"):
    open(os.path.join(u, f), "w").close()
script("late.sh", 'echo "timers overdue: $(cat %s/late)"; exit 1' % t)
allow = os.path.join(t, "allow")
def jrun(now_min, allowed, late, state="inactive", works=True):
    reset(state=state)
    open(t + "/late", "w").write(late)
    open(allow, "w").write("# c\n" + allowed)
    os.environ["HEALTH_JOBS_ALLOW"] = allow
    return rrun(now_min)
def starts():
    return open(sc_log).read().count(" start ") if os.path.exists(sc_log) else 0
conf("late 1m card run-timer-job late.sh\n")
rc, out = jrun(100, "jobx.timer\n", "jobx.timer last ran 9000s ago (limit 1800s)")
check("30a allowed + overdue: started once, --no-block, card still opens",
      starts() == 1 and "start --no-block jobx.service" in open(sc_log).read()
      and ncards() == 1 and "started jobx.service" in open(cards).read(), out)
rc, out = jrun(100, "jobx.timer\n", "other.timer last ran 9000s ago")
check("30b not listed: alert only", starts() == 0 and ncards() == 1
      and "not in allow-list" in open(cards).read(), out)
rc, out = jrun(100, "post-x.timer\n", "post-x.timer last ran 9000s ago")
check("30c listed but denied (posts to GitHub): alert only",
      starts() == 0 and ncards() == 1 and "deny list" in open(cards).read(), out)
rc, out = jrun(100, "", "jobx.timer last ran 9000s ago")
check("30d empty allow-list (as shipped): alert only", starts() == 0 and ncards() == 1, out)
for st in ("active", "activating"):
    rc, out = jrun(100, "jobx.timer\n", "jobx.timer last ran 9000s ago", state=st)
    check("30e service %s: never started again" % st, starts() == 0 and ncards() == 1, out)
reset(state="inactive")
for mn in (100, 101, 102, 103):
    open(allow, "w").write("jobx.timer\n"); open(t + "/late", "w").write("jobx.timer last ran 9000s ago")
    rc, out = rrun(mn)
check("30f cap: 3 starts in 24 h, 4th refused", starts() == 3 and "paused: 3 tries" in out, (starts(), out))
rc, out = jrun(100, "jobx.timer\n", "jobx.timer last ran 9000s ago")
shp = os.path.join(proc, "4242"); os.makedirs(shp)
open(shp + "/cmdline", "wb").write(b"python3\0/x/tools/ship\0msg\0")
open(shp + "/status", "w").write("Uid:\t%d\t0\t0\t0\n" % os.getuid())
open(shp + "/stat", "w").write("4242 (ship) S" + " 0" * 18 + " 99000 0\n")
rc, out = jrun(100, "jobx.timer\n", "jobx.timer last ran 9000s ago")
check("30g ship running: no start", starts() == 0, out)
shutil.rmtree(shp)
del os.environ["HEALTH_JOBS_ALLOW"]
check("30h shipped allow-list has no entries",
      not [l for l in open(os.path.join(d, "timer-jobs.allow")).read().splitlines()
           if l.strip() and not l.startswith("#")])

# 28 check-app-port.sh: env file read, any HTTP status ok, dead -> fail.
C = os.path.join(d, "checks", "check-app-port.sh")
import http.server, threading
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(401); self.end_headers()
    def log_message(self, *a): pass
srv = http.server.HTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
envf = os.path.join(t, "app.env")
def port_check():
    return subprocess.run(["sh", C, envf], capture_output=True, text=True, timeout=30)
open(envf, "w").write("COMMS_REPO=x/y\nBIND=127.0.0.1\nPORT=%d\n" % srv.server_port)
r = port_check()
check("28a app answers (HTTP 401 counts), port from env file",
      r.returncode == 0 and "HTTP 401" in r.stdout, r.stdout + r.stderr)
srv.shutdown(); srv.server_close()
r = port_check()
check("28b port dead: fails with the port in the reason",
      r.returncode == 1 and str(srv.server_port) in r.stdout, r.stdout)
open(envf, "w").write("BIND=127.0.0.1\nPORT=1;touch %s/pwn\n" % t)
r = port_check()
check("28c bad PORT value: fails, nothing executed",
      r.returncode == 1 and not os.path.exists(t + "/pwn"), r.stdout)

# 21 heartbeat stamp (#521): every run writes the run time next to the state
stamp = os.path.join(t, "health-last-run")
if os.path.exists(stamp): os.remove(stamp)
rc, out = rrun(500)
check("21 run writes health-last-run (epoch of the run)",
      os.path.exists(stamp) and open(stamp).read().strip().isdigit(), out)
# 22 real manifest (#526): every SCRIPT in checks.conf is in git as
# 100755. A 100644 script deploys as "cannot start: Permission denied".
modes = {}
ls = subprocess.run(["git", "-C", d, "ls-files", "-s", "checks"],
                    capture_output=True, text=True)
for ln in ls.stdout.splitlines():
    meta, path = ln.split("\t", 1)
    modes[os.path.basename(path)] = meta.split()[0]
bad = []
for ln in open(os.path.join(d, "checks.conf")):
    f = ln.split()
    if f and not f[0].startswith("#") and len(f) >= 5:
        if modes.get(f[4]) != "100755":
            bad.append("%s=%s" % (f[4], modes.get(f[4], "missing")))
check("22 checks.conf scripts are in git and executable (100755)",
      ls.returncode == 0 and modes and not bad, bad or ls.stderr)

# 23 a script without +x: clear reason, not the raw OSError (#526).
open(m + "/checks/noexec.sh", "w").write("#!/bin/sh\necho hi\n")
os.chmod(m + "/checks/noexec.sh", 0o644)
conf("noexec 1m log - noexec.sh\n")
rc, out = run(600)
check("23 non-executable script: 'not executable: noexec.sh'",
      "not executable: noexec.sh" in out, out)

# 29 job PATH (#531, #2633): tools/board runs gh by bare name
# from ~/.local/bin; the clock job passes that PATH to its unit.
job = open(os.path.join(d, "../../clock/user-jobs-fast.d/run-health-checks")).read()
want = 'export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin"'
check("29 clock job sets PATH with ~/.local/bin and passes it (--setenv=PATH)",
      job.count(want) == 1 and "--setenv=PATH" in job, job[:200])

# 24-26 per-check timeout (#532): TIMEOUT=N in ARGS.
def listing(env_timeout=None):
    env = dict(os.environ, HEALTH_CONF=m + "/checks.conf")
    env.pop("HEALTH_TIMEOUT", None)
    if env_timeout:
        env["HEALTH_TIMEOUT"] = env_timeout
    p = subprocess.run([sys.executable, "-I", R, "--list"], env=env,
                       capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout + p.stderr
if os.path.exists(STATE): os.remove(STATE)
conf("slow 1m log - slow.sh TIMEOUT=2\n")
t0 = time.time(); rc, out = run(5, timeout="20"); took = time.time() - t0
pid = int(open(t + "/slowpid").read())
def alive(pid):  # a zombie waiting to be reaped counts as dead
    try:
        return open(f"/proc/{pid}/stat").read().split(") ")[1][0] != "Z"
    except OSError:
        return False
for _ in range(20):  # the reaper may need a moment
    if not alive(pid): break
    time.sleep(0.1)
check("24a TIMEOUT=2, sleeps 5 (env default 20): 'timed out after 2 s'",
      took < 4.5 and "slow: FAIL: timed out after 2 s" in out, (round(took, 1), out))
check("24b the whole group is killed: the background sleep is gone",
      not alive(pid), pid)
conf("plain 1m log - okay.sh\nlong 1m log - args.sh a TIMEOUT=300 b\n")
rc, out = listing()
check("25a no TIMEOUT, no HEALTH_TIMEOUT: default 20 s; TIMEOUT=300 kept",
      rc == 0 and re.search(r"plain .* timeout 20 s", out)
      and re.search(r"long .* timeout 300 s", out), out)
rc, out = run(9)
check("25b TIMEOUT= is not passed to the script, other args are",
      "long: ok: args: a b" in out, out)
conf("t0 1m log - okay.sh TIMEOUT=0\nt1 1m log - okay.sh TIMEOUT=901\n"
     "t2 1m log - okay.sh TIMEOUT=abc\nt3 1m log - okay.sh TIMEOUT=2.5\n"
     "t4 1m log - okay.sh TIMEOUT=\nt5 1m log - okay.sh TIMEOUT=5 TIMEOUT=6\n"
     "t6 1m log - okay.sh TIMEOUT=007\nok 1m log - okay.sh TIMEOUT=900\n")
rc, out = listing()
check("26 bad TIMEOUT values: 7 refused with reasons in --list, exit 2, 900 ok",
      rc == 2 and out.count("bad TIMEOUT") == 6 and "TIMEOUT given twice" in out
      and out.count("(skipped)") == 7 and re.search(r"ok .* timeout 900 s", out), out)
# 27 (#599) fail -> pass: the open P1 card goes to Verify once.
vlog = os.path.join(t, "vlog")
open(t + "/card2", "w").write('#!/bin/sh\n[ ! -e %s/cardfail ] || exit 1\n'
    'printf "%%s|" "$@" >> %s; echo; echo "Queued: #77 $2"\n' % (t, cards))
open(t + "/vfy", "w").write('#!/bin/sh\n[ ! -e %s/vfail ] || { echo no >&2; exit 1; }\n'
    'printf "%%s|" "$@" >> %s; echo >> %s\n' % (t, vlog, vlog))
for f in ("card2", "vfy"): os.chmod(t + "/" + f, 0o755)
def vrun(mn):
    env = dict(os.environ, HEALTH_CONF=m + "/checks.conf", HEALTH_STATE=STATE,
               HEALTH_NOW=str(mn * 60 + 7), HEALTH_CARD_CMD=t + "/card2 Queued",
               HEALTH_VERIFY_CMD=t + "/vfy verify")
    p = subprocess.run([sys.executable, "-I", R], env=env,
                       capture_output=True, text=True, timeout=60)
    return p.stdout + p.stderr
def nv(): return open(vlog).read().count("verify|77|") if os.path.exists(vlog) else 0
for f in (STATE, cards):
    if os.path.exists(f): os.remove(f)
conf("vf 1m card - flaky.sh\n")
open(t + "/res", "w").write("bad")
vrun(100); vrun(101)
check("27a still failing: verify not called", nv() == 0, nv())
open(t + "/res", "w").write("ok")
out = vrun(102)
check("27b fail -> pass: verify called once for #77 with 'passed again'",
      nv() == 1 and "passed again" in open(vlog).read(), (nv(), out))
vrun(103); vrun(104)
check("27c stays ok: verify not called again", nv() == 1, nv())
# a failing verify is retried, 3 tries at most
open(t + "/res", "w").write("bad"); vrun(110)
open(t + "/res", "w").write("ok"); open(t + "/vfail", "w").close()
outs = [vrun(111 + i) for i in range(5)]
check("27d verify failing: 3 tries then stop (no loop)",
      sum("try" in o and "of 3" in o for o in outs) == 3, outs)
os.remove(t + "/vfail")
open(t + "/res", "w").write("bad"); vrun(120); vrun(121)
open(t + "/res", "w").write("ok"); vrun(122)
check("27e a later failure/pass cycle verifies again", nv() == 2, nv())

# 28 (#737) fail, pass, fail: one card, one comment, one move back.
def lines(f):
    return open(f).read().splitlines() if os.path.exists(f) else []
def cardn(): return open(cards).read().count("Queued|P1 health") if os.path.exists(cards) else 0
def reset():
    for f in (STATE, cards, vlog, t + "/blog", t + "/slog", t + "/isopen"):
        if os.path.exists(f): os.remove(f)
reset()
conf("fl 1m card - flaky.sh\n")
open(t + "/res", "w").write("bad"); vrun(200)
open(t + "/res", "w").write("ok"); vrun(201)
open(t + "/res", "w").write("bad"); out = vrun(202)
check("28a fail, pass, fail: exactly one card", cardn() == 1, lines(cards))
check("28b one comment on #77 naming the check",
      len(lines(t + "/slog")) == 1 and "o/board#77|" in lines(t + "/slog")[0]
      and "fl failed again" in lines(t + "/slog")[0], lines(t + "/slog"))
check("28c one move of #77 back to Queued",
      [l for l in lines(t + "/blog") if l.startswith("move|")] == ["move|77|Queued|"],
      lines(t + "/blog"))
# #2153: the gate exempts only a voice whose last word is router|service
sl0 = lines(t + "/slog")[0].split("|")
voice = sl0[sl0.index("--as") + 1] if "--as" in sl0 else ""
check("28c2 the alert is posted with an exempt voice (#2153)",
      voice.split()[-1:] in (["service"], ["router"]), sl0)
vrun(203)
check("28d still failing: no more comments, cards or moves",
      cardn() == 1 and len(lines(t + "/slog")) == 1, (cardn(), lines(t + "/slog")))
open(t + "/res", "w").write("ok"); vrun(204); vrun(205)
check("28e passes again: verified again, once", nv() == 2, nv())
# #768: no board repo known -> no comment (never a bare #N), retried
os.environ["REPO"] = ""; os.environ["BOARD_CONFIG"] = t + "/none"
open(t + "/res", "w").write("bad"); out = vrun(206)
check("28n no board repo: no comment, says why", len(lines(t + "/slog")) == 1
      and "no board repo" in out and cardn() == 1, (out, lines(t + "/slog")))
os.environ["REPO"] = "o/board"; del os.environ["BOARD_CONFIG"]
# the old card was closed meanwhile: a new card is opened
open(t + "/isopen", "w").write("1")
open(t + "/res", "w").write("bad"); vrun(207)
check("28f card closed: a new card is added", cardn() == 2, lines(cards))
# gh failing (exit 3): no card, no comment; retried next run
reset()
open(t + "/res", "w").write("bad"); vrun(210)
open(t + "/res", "w").write("ok"); vrun(211)
open(t + "/isopen", "w").write("3")
open(t + "/res", "w").write("bad"); out = vrun(212)
check("28g gh failing: no twin, no comment, says retry",
      cardn() == 1 and not lines(t + "/slog") and "retry next run" in out, (lines(cards), out))
os.remove(t + "/isopen"); vrun(213)
check("28h next run reuses the card: one comment, still one card",
      cardn() == 1 and len(lines(t + "/slog")) == 1, (lines(cards), lines(t + "/slog")))

# #1014 (was #804): the card has an open ask, the secretary refuses a
# plain comment. The runner retries with `say --withdraw` (the alert
# goes out, the old ask is retired) and moves the card to Queued.
# sstub refuses unless --withdraw is among its arguments.
def ask_stub(withdraw_ok):
    open(t + "/sstub", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s/slog; echo >> %s/slog\n'
        'case " $* " in *" --withdraw "*) exit %d;; esac\n'
        'echo "secretary: refused: would hide the open question on o/board#77 (its buttons)" >&2; exit 2\n'
        % (t, t, 0 if withdraw_ok else 1))
ask_stub(True)
reset()
open(t + "/res", "w").write("bad"); vrun(220)
open(t + "/res", "w").write("ok"); vrun(221)
open(t + "/res", "w").write("bad"); out = vrun(222)
sl = lines(t + "/slog")
mv = [l for l in lines(t + "/blog") if l.startswith("move|") and "Queued" in l]
check("28i open ask: alert posted via --withdraw, card moved to Queued, no twin",
      len(sl) == 2 and "--withdraw" in sl[1] and "failed again" in sl[1]
      and len(mv) == 1 and cardn() == 1, (out, sl, lines(t + "/blog")))
# withdraw refused too (gh down): no move, no twin, retried next run
ask_stub(False)
reset()
open(t + "/res", "w").write("bad"); vrun(230)
open(t + "/res", "w").write("ok"); vrun(231)
open(t + "/res", "w").write("bad"); out = vrun(232)
check("28j withdraw fails: no move, no twin, says retry",
      "retry next run" in out and cardn() == 1
      and not [l for l in lines(t + "/blog") if l.startswith("move|") and "Queued" in l],
      (out, lines(t + "/slog"), lines(t + "/blog")))
open(t + "/sstub", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s/slog; echo >> %s/slog\n' % (t, t))

# 29 (#865) board add times out but made the card: no twin.
# addto: logs the add, "creates" the card (writes it to found), then
# hangs past HEALTH_ADD_TIMEOUT, like the 60 s timeouts in the journal.
open(t + "/addto", "w").write('#!/bin/sh\nprintf "%%s|" "$@" >> %s; echo >> %s\n'
    'printf \'[{"number": 9, "title": "P1 health: other failing"},'
    ' {"number": 856, "title": "%%s"}]\' "$2" > %s/found\nsleep 5\n' % (cards, cards, t))
os.chmod(t + "/addto", 0o755)
def trun(mn, card="/addto Queued"):
    env = dict(os.environ, HEALTH_CONF=m + "/checks.conf", HEALTH_STATE=STATE,
               HEALTH_NOW=str(mn * 60 + 7), HEALTH_CARD_CMD=t + card,
               HEALTH_VERIFY_CMD=t + "/vfy verify", HEALTH_ADD_TIMEOUT="1")
    p = subprocess.run([sys.executable, "-I", R], env=env,
                       capture_output=True, text=True, timeout=60)
    return p.stdout + p.stderr
def reset2():
    reset()
    for f in (t + "/found", t + "/findrc"):
        if os.path.exists(f): os.remove(f)
reset2()
conf("tw 1m card - flaky.sh\n")
open(t + "/res", "w").write("bad")
out = trun(300)
st = json.load(open(STATE))["tw"]
check("29a add timed out but made #856: one add, #856 kept, carded",
      cardn() == 1 and st.get("card_n") == "856" and st.get("carded") is True
      and "#856 already exists" in out and "retry next run" not in out,
      (lines(cards), st, out))
out = trun(301) + trun(302)
check("29b next runs: no second add (no twin)", cardn() == 1, (lines(cards), out))
check("29c the found card is adopted onto the board",
      "adopt|856|" in lines(t + "/blog"), lines(t + "/blog"))
open(t + "/res", "w").write("ok"); trun(303)
check("29d check passes: #856 goes to Verify", "verify|856|" in open(vlog).read(),
      open(vlog).read())
# an open card from an earlier timeout exists before the add: no add
reset2()
open(t + "/found", "w").write('[{"number": 858, "title": "P1 health: tw failing"}]')
open(t + "/res", "w").write("bad"); out = trun(310)
check("29e open card with the exact title: reused, no add",
      cardn() == 0 and json.load(open(STATE))["tw"].get("card_n") == "858", (lines(cards), out))
# a longer title is not the same card
reset2()
open(t + "/found", "w").write('[{"number": 5, "title": "P1 health: tw failing again"}]')
trun(320, card="/card2 Queued")
check("29f only an exact title match counts: a card is added",
      json.load(open(STATE))["tw"].get("card_n") == "77", json.load(open(STATE))["tw"])
# lookup failing: no add (a twin is worse than a late alert), retried
reset2()
open(t + "/findrc", "w").write("1")
out = trun(330, card="/card2 Queued")
st = json.load(open(STATE))["tw"]
check("29g lookup failing: no add, not carded, says retry",
      cardn() == 0 and not st.get("carded") and "lookup failed" in out, (lines(cards), out))
os.remove(t + "/findrc"); trun(331, card="/card2 Queued")
check("29h lookup back: the retry adds one card",
      cardn() == 1 and json.load(open(STATE))["tw"].get("card_n") == "77", lines(cards))

# 30 #1025: a failed check is re-run hourly (cap: its period), not only
#   in its slot; --run NAME runs one check now.
for f in ("found", "findrc", "cardfail"):
    if os.path.exists(t + "/" + f): os.remove(t + "/" + f)
if os.path.exists(STATE): os.remove(STATE)
conf("flaky 24h card - flaky.sh\nokay 24h log - okay.sh\n")
sd = slot("flaky", 1440); b = 1440 * 100 + sd
open(t + "/res", "w").write("bad"); run(b)
rc, out = run(b + 59)
check("30a failed 24h check: not re-run after 59 min", "flaky:" not in out, out)
open(t + "/res", "w").write("ok")
rc, out = run(b + 60)
st = json.load(open(STATE))["flaky"]
check("30b failed 24h check: re-run after 60 min, fix clears it",
      "flaky: ok" in out and "recovered" in out and st["status"] == "ok", out)
rc, out = run(b + 120)
check("30c passing 24h check: no hourly re-run", "flaky:" not in out, out)
# 30d --run NAME: only that entry changes, result printed, rc 0/1
st0 = {"okay": {"status": "ok", "last_min": 5, "text": "old"},
       "flaky": {"status": "fail", "last_min": 5, "text": "x", "carded": True},
       "gone": {"status": "ok"}}
json.dump(st0, open(STATE, "w"))
open(t + "/res", "w").write("bad")
rc, out = run(b + 200, "--run", "flaky")
st = json.load(open(STATE))
check("30d --run NAME: runs it now, prints, rc 1 on fail, only its entry changes",
      rc == 1 and "flaky: FAIL: flaky says bad" in out and st["okay"] == st0["okay"]
      and st["gone"] == st0["gone"] and st["flaky"]["last_min"] == b + 200, (rc, out, st))
open(t + "/res", "w").write("ok")
rc, out = run(b + 201, "--run", "flaky")
check("30e --run NAME passing: rc 0, status ok", rc == 0
      and json.load(open(STATE))["flaky"]["status"] == "ok", (rc, out))
rc, out = run(b + 202, "--run", "nosuch")
check("30f --run unknown NAME: exit 2, says so, state untouched",
      rc == 2 and "unknown check: nosuch" in out
      and json.load(open(STATE))["flaky"]["last_min"] == b + 201, (rc, out))

# 31 #1870: the folded app-from-other-host and claude-code-verify checks,
# taken from the REAL checks.conf, run from the runner; failure -> card.
import shutil
real = open(os.path.join(d, "checks.conf")).read().splitlines()
lines = [l for l in real if re.match(r"(app-from-other-host|claude-code-verify) ", l)]
for w in ("check-app-from-other-host.sh", "check-claude-code-verify.sh"):
    shutil.copy(os.path.join(d, "checks", w), m + "/checks/" + w)
open(t + "/fakeapp", "w").write("#!/bin/sh\necho app probe\nexit 1\n")
open(t + "/fakedaily", "w").write("#!/bin/sh\nexit 0\n")
os.makedirs(t + "/vst", exist_ok=True)
open(t + "/vst/ALERT-claude-binary", "w").write("binary mismatch\n")
open(t + "/app.env", "w").write("APP_CHECK_URL=x\n")
os.environ.update(APP_CHECK_CONF=t + "/app.env", APP_CHECK_SCRIPT=t + "/fakeapp",
                  DAILY=t + "/fakedaily", STATE_DIR=t + "/vst")
if os.path.exists(STATE): os.remove(STATE)
if os.path.exists(cards): os.remove(cards)
conf("\n".join(lines) + "\n")
rc, out = run(1440 * 200 + max(slot("claude-code-verify", 1440), slot("app-from-other-host", 1)))
check("31a real conf has both folded lines", len(lines) == 2, lines)
check("31b both folded checks run from the runner and fail",
      "app-from-other-host: FAIL" in out and "claude-code-verify: FAIL" in out, out)
cs = open(cards).read() if os.path.exists(cards) else ""
check("31c a failing folded check raises its card",
      "app-from-other-host" in cs and "claude-code-verify" in cs, cs)

# 32 #1890: office-watchdog and watch-verify from the REAL conf, fakes, failure -> card
lines = [l for l in real if re.match(r"(office-watchdog|watch-verify) ", l)]
for w in ("check-office.sh", "check-watch-verify.sh"):
    shutil.copy(os.path.join(d, "checks", w), m + "/checks/" + w)
open(t + "/fakeoffice", "w").write("import sys\nsys.exit(2)\n")
open(t + "/fakewv", "w").write("import sys\nsys.exit(1)\n")
os.environ.update(OFFICE_SCRIPT=t + "/fakeoffice", WATCH_VERIFY=t + "/fakewv")
if os.path.exists(STATE): os.remove(STATE)
if os.path.exists(cards): os.remove(cards)
conf("\n".join(lines) + "\n")
rc, out = run(1440 * 300 + max(slot("office-watchdog", 5), slot("watch-verify", 1)))
check("32a real conf has both lines", len(lines) == 2, lines)
check("32b both checks run from the runner and fail",
      "office-watchdog: FAIL" in out and "watch-verify: FAIL" in out, out)
cs = open(cards).read() if os.path.exists(cards) else ""
check("32c a failing check raises its card",
      "office-watchdog" in cs and "watch-verify" in cs, cs)

print("---"); print("failed", fails)
sys.exit(1 if fails else 0)
PY
