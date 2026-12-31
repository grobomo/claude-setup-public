# Offline test for #4249: a route row in state review whose stored PR
# merged, while the worker has two other open PRs (one red): the tick
# repoints the row to the red PR and starts a fix run on it, instead of
# only saying "waiting for my review". S=path overrides the router.
import atexit, os, shutil, sqlite3, subprocess, sys, tempfile, json

HERE = os.path.dirname(os.path.abspath(__file__))
S = os.environ.get("S") or os.path.join(HERE, "..", "..", "tools", "route-cards-to-workers")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, ignore_errors=True)
fails = 0


def chk(name, ok, out=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    if not ok:
        fails += 1
        print("      out:", out[-1500:])


def sh(name, body):
    p = os.path.join(T, "bin", name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w").write("#!/bin/bash\n" + body + "\n")
    os.chmod(p, 0o755)


for d in ("proc", "prs", "state", "out", "xdg", "exam/results"):
    os.makedirs(os.path.join(T, d), exist_ok=True)
sh("cards", 'cat "$RT/cards.json"')
sh("prs", 'if [ "$1" = --open ]; then echo "[]"; exit; fi\ncat "$RT/prs/$2" 2>/dev/null || echo "[]"')
sh("start", 'echo "start $*" >>"$RT/log"; n=${!#}; d=$RT/proc/4; mkdir -p "$d"\n'
   'printf "4 (a) b) S 1 4 4 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\\n" >"$d/stat"\necho "4 777"')
sh("stop", 'echo "stop $*" >>"$RT/log"')
for c in ("act", "secretary", "unblock"):
    sh(c, 'echo "act $*" >>"$RT/log"')
sh("review", 'echo "verdict: changes"')
sh("save", "echo saved")
sh("prview", 'echo "{\\"url\\":\\"u\\",\\"state\\":\\"OPEN\\",\\"mergedAt\\":null,\\"commits\\":[{\\"committedDate\\":\\"2020-01-01T00:00:00Z\\",\\"parents\\":[1],\\"messageHeadline\\":\\"x\\"}]}"')
open(T + "/board.env", "w").write("REPO=o/r\nPUBLIC_REPO=o/p\n")
open(T + "/log", "w").close()
open(T + "/limits.csv", "w").close()
open(T + "/exam/results/results.tsv", "w").write("s\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n")
open(T + "/meminfo", "w").write("MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n")
open(T + "/loadavg", "w").write("0.5 1.00 1.00 1/200 999\n")
json.dump([{"number": 20, "status": "Now", "prio": 0, "pin": False, "state": "OPEN",
            "labels": ["worker-ok"]}], open(T + "/cards.json", "w"))
# 3761 merged (not OPEN: filtered out); 3747 red, 3753 green
json.dump([{"number": 3761, "state": "MERGED", "url": "u/pull/3761", "head": "h",
            "mergedAt": "2020-01-01T00:00:00Z"},
           {"number": 3747, "state": "OPEN", "url": "u/pull/3747", "head": "h", "fix": "ci: test failed"},
           {"number": 3753, "state": "OPEN", "url": "u/pull/3753", "head": "h"}],
          open(T + "/prs/20", "w"))

b = T + "/bin/"
env = dict(os.environ, RT=T, ROUTE_DB=T + "/routes.db", ROUTE_PROC=T + "/proc", STATE_DIR=T + "/state",
           BOARD_CONFIG=T + "/board.env", ROUTE_PRVIEW_CMD=b + "prview", ROUTE_UNBLOCK_CMD=b + "unblock",
           XDG_STATE_HOME=T + "/xdg", ROUTE_CARDS_CMD=b + "cards", ROUTE_PRS_CMD=b + "prs",
           ROUTE_START_CMD=b + "start", ROUTE_STOP_CMD=b + "stop", ROUTE_REVIEW_WAIT="10",
           ROUTE_REVIEW_JOBS=T + "/jobs", ROUTE_REVIEW_CMD=b + "review", ROUTE_SAVE_CMD=b + "save",
           ROUTE_ACT_CMD=b + "act", ROUTE_SECRETARY_CMD=b + "secretary",
           ROUTE_P0_SPLIT="off", REVIEW_DIR=T + "/rev", ROUTE_LIMITS=T + "/limits.csv",
           ROUTE_WORKERS="claude2", ROUTE_OUT=T + "/out", PATH=b + ":" + os.environ["PATH"],
           ROUTE_EXAM_AUTO="off", EXAM=T + "/exam", ROUTE_P0_GRACE_S="0",
           ROUTE_MEMINFO=T + "/meminfo", ROUTE_LOADAVG=T + "/loadavg")

# first tick creates the schema; then plant the row
subprocess.run([sys.executable, "-I", S], env=env, capture_output=True, text=True)
c = sqlite3.connect(T + "/routes.db")
c.execute("DELETE FROM routes")
c.execute("INSERT INTO routes(card,worker,started,pid,state,pr) VALUES(20,'claude2',1,0,'review','u/pull/3761')")
c.commit()
open(T + "/log", "w").close()
env["ROUTE_SPLIT_KICK"] = "off"
r = subprocess.run([sys.executable, "-I", S], env=env, capture_output=True, text=True)
out = r.stdout + r.stderr
log = open(T + "/log").read()
row = c.execute("SELECT pr FROM routes WHERE card=20").fetchone()
c.close()
chk("R1 fix run started on the red open PR", "start claude2 20" in log and "u/pull/3747" in log, out + log)
chk("R2 row repointed to the red PR", row == ("u/pull/3747",), out + str(row))
chk("R3 no 'waiting for the auto reviewer (u/pull/3761)'", "waiting for the auto reviewer (u/pull/3761)" not in out, out)
chk("R4 output names the new PR (repoint line)", "row now follows u/pull/3747" in out, out)
print("failed" if fails else "ok")
sys.exit(1 if fails else 0)
