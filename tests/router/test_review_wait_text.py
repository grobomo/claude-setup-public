# Offline test for #4887: the review wait line names the real wait:
# blocked card -> "card blocked after PR X", auto review .ok at head
# -> "reviewed, waiting for merge", else the old text. S=path
# overrides the router.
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
HEAD = "29b2d46ff3351234"
b = T + "/bin/"
env = dict(os.environ, RT=T, ROUTE_DB=T + "/routes.db", ROUTE_PROC=T + "/proc", STATE_DIR=T + "/state",
           BOARD_CONFIG=T + "/board.env", ROUTE_PRVIEW_CMD=b + "prview", ROUTE_UNBLOCK_CMD=b + "unblock",
           XDG_STATE_HOME=T + "/xdg", ROUTE_CARDS_CMD=b + "cards", ROUTE_PRS_CMD=b + "prs",
           ROUTE_START_CMD=b + "start", ROUTE_STOP_CMD=b + "stop", ROUTE_REVIEW_WAIT="10",
           ROUTE_REVIEW_JOBS=T + "/jobs", ROUTE_REVIEW_CMD=b + "review", ROUTE_SAVE_CMD=b + "save",
           ROUTE_ACT_CMD=b + "act", ROUTE_SECRETARY_CMD=b + "secretary",
           ROUTE_P0_SPLIT="off", REVIEW_DIR=T + "/rev", ROUTE_LIMITS=T + "/limits.csv",
           ROUTE_WORKERS="claude2", ROUTE_OUT=T + "/out", PATH=b + ":" + os.environ["PATH"],
           ROUTE_EXAM_AUTO="off", EXAM=T + "/exam", ROUTE_P0_GRACE_S="0", ROUTE_SPLIT_KICK="off",
           UNBLOCK_AFTER_CACHE=T + "/after.json",
           ROUTE_MEMINFO=T + "/meminfo", ROUTE_LOADAVG=T + "/loadavg")
os.makedirs(T + "/rev", exist_ok=True)
json.dump([{"number": 4170, "state": "OPEN", "url": "u/pull/4170", "head": HEAD}],
          open(T + "/prs/20", "w"))
subprocess.run([sys.executable, "-I", S], env=env, capture_output=True, text=True)


def tick(labels, ok, cache):
    json.dump([{"number": 20, "status": "Now", "prio": 0, "pin": False, "state": "OPEN",
                "labels": labels}], open(T + "/cards.json", "w"))
    okf = T + "/rev/pr-4170-" + HEAD[:12] + ".ok"
    if ok:
        open(okf, "w").close()
    elif os.path.exists(okf):
        os.remove(okf)
    if cache is None:
        if os.path.exists(T + "/after.json"):
            os.remove(T + "/after.json")
    else:
        json.dump(cache, open(T + "/after.json", "w"))
    c = sqlite3.connect(T + "/routes.db")
    c.execute("DELETE FROM routes")
    c.execute("INSERT INTO routes(card,worker,started,pid,state,pr)"
              " VALUES(20,'claude2',1,0,'review','u/pull/4170')")
    c.commit()
    c.close()
    r = subprocess.run([sys.executable, "-I", S], env=env, capture_output=True, text=True)
    return r.stdout + r.stderr


o = tick(["worker-ok", "blocked"], True, {"20": {"updated": "x", "after": " PR 4073, PR 4102"}})
chk("W1 blocked card names its After: PRs", "card blocked after PR 4073, PR 4102 (u/pull/4170)" in o, o)
chk("W2 blocked card: no auto reviewer text", "waiting for the auto reviewer" not in o, o)
o = tick(["worker-ok", "blocked"], False, None)
chk("W3 blocked, no cache: says waiting for unblock", "card blocked, waiting for unblock (u/pull/4170)" in o, o)
o = tick(["worker-ok"], True, None)
chk("W4 .ok at head: reviewed, waiting for merge", "reviewed, waiting for merge (u/pull/4170)" in o, o)
o = tick(["worker-ok"], False, None)
chk("W5 no block, no .ok: old text", "waiting for the auto reviewer (u/pull/4170)" in o, o)
print("failed" if fails else "ok")
sys.exit(1 if fails else 0)
