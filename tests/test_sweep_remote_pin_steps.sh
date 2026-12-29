#!/bin/bash
# #4141: sweep_remote counts running pin_steps rows as known (a pin-step
# run is not stopped as a leftover); a router stop records "stopped" and
# "stopped" does not hold the next pin-step. S=router path (mutations).
# holds the next one for PIN_STEP_RETRY_MIN. Plus the route-start prompt.
# S=path overrides the router, RS= route-start (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
RS=${RS:-"$D/tools/route-start"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -1500}"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state/PIN" "$T/out"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --open ]; then echo "[]"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
# fake start: a live process 4N with start time 777
sh_ start 'echo "start $*" >>"$RT/log"; n=${!#}; d=$RT/proc/4$n; mkdir -p "$d"
printf "4$n (a) b) S 1 4$n 4$n 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
echo "4$n 777"'
sh_ stop 'echo "stop $*" >>"$RT/log"; rm -rf "$RT/proc/$3"'
for c in act secretary unblock; do sh_ $c 'echo "act $*" >>"$RT/log"'; done
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off ROUTE_P0_SPLIT=off
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam ROUTE_P0_GRACE_S=0; mkdir -p "$EXAM/results"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
export PIN_STEP_AFTER_MIN=10 PIN_STEP_RETRY_MIN=60
TK=$STATE_DIR/router-worker-ticks.jsonl
echo 20 >"$STATE_DIR/PIN/claude2"

r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
reset() { rm -rf "$T/routes.db" "$T/proc"/* "$T/out"/* "$STATE_DIR/P0"; : >"$T/log"; }
# ticks M: claude2 "pinned to #20" rows from M min ago to 1 min ago
ticks() { now=$(date +%s); : >"$TK"; for a in "$1" 1; do
  printf '{"t":%s,"w":"claude2","state":"pinned","why":"pinned to #20"}\n' $((now - a*60)) >>"$TK"; done; }
db() { python3 -I -c 'import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$T/routes.db" "$1"; }
q='"prio":0,"pin":false,"state":"OPEN"'
C20="{\"number\":20,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]}"
P0C="{\"number\":1728,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]},{\"number\":21,\"status\":\"Queued\",$q,\"labels\":[\"worker-ok\",\"p0-of-1728\"]}"
p0() { printf '{"card":1728,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"; }

# #3639: the pinned worker on a remote host (roster). Fake ssh =
# worker-ctl with its state in remote.json; rstart = route-start
# (ROUTE_PROMPT_ONLY=1: a prompt, as the remote path asks).
cat >"$T/bin/fakessh" <<'EOF'
#!/usr/bin/python3 -I
import json, os, sys
rt = os.environ["RT"]; t = sys.argv[-1].split()
open(rt + "/ssh.log", "a").write(sys.argv[-2] + " " + sys.argv[-1] + "\n")
p = rt + "/remote.json"
st = json.load(open(p)) if os.path.exists(p) else {}
if t[0] == "start":
    open(rt + "/rprompt", "w").write(sys.stdin.read())
    st.setdefault(t[1], {})[t[2]] = {"pid": 5000 + int(t[2]), "start": 111,
                                     "state": "running", "out": "did nothing"}
    json.dump(st, open(p, "w")); print(5000 + int(t[2]), 111)
elif t[0] == "status":
    print(json.dumps({"user": "claude2", "routes": [
        {"card": int(c), "pid": r["pid"], "start": r["start"], "state": r["state"]}
        for c, r in st.get("claude2", {}).items()]}))
elif t[0] == "result":
    r = st.get(t[1], {}).get(t[2], {})
    print(json.dumps({"card": int(t[2]), "state": r.get("state", "none"),
                      "rc": 0, "out": r.get("out", ""), "err_tail": ""}))
EOF
sh_ rstart 'echo "start $* only=$ROUTE_PROMPT_ONLY" >>"$RT/log"
echo "PIN PROMPT $*"'
chmod +x "$T/bin/fakessh" "$T/bin/rstart"
rr() { OUT=$(ROUTE_START_CMD=$T/bin/rstart ROUTE_REMOTE=1 ROUTE_ROSTER=$T/roster \
  ROUTE_SSH=$T/bin/fakessh ROUTE_SSH_TIMEOUT=5 python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
printf 'vps2 claude2 1\n' >"$T/roster"
echo "[$C20]" >"$T/cards.json"
sqlx() { python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute(sys.argv[2]);c.commit()' "$T/routes.db" "$1"; }
reset; rm -f "$T/remote.json" "$T/ssh.log"; ticks 11; rr; rr
chk "X1 live pin-step run: sweep does not stop it" '! grep -q " stop claude2" "$T/ssh.log" && [[ $OUT != *"leftover claude2"* ]] && [ "$(db "SELECT state FROM pin_steps")" = "('"'"'running'"'"',)" ]'
sqlx "DELETE FROM pin_steps"; rr
chk "X2 run with no row at all: still a leftover" '[[ $OUT == *"leftover claude2 run on vps2 with no row"* ]]'
# X3: Router.stop on a pin-step run records stopped
python3 -I - "$S" "$T/routes.db" >"$T/x3.out" 2>&1 <<'P'
import sys, importlib.machinery, importlib.util, sqlite3, time
l = importlib.machinery.SourceFileLoader("rt", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("rt", l)); l.exec_module(m)
c = sqlite3.connect(sys.argv[2])
c.execute("INSERT INTO pin_steps(card,worker,started,pid,st,state) VALUES(20,'claude2',1,0,0,'running')"); c.commit()
r = m.Router.__new__(m.Router); r.c = c; r.dry = False
r.where = lambda w: None
m.alive = lambda *a: False
r.stop("claude2", "pin-step-20", 0, 0); c.commit()
print(c.execute("SELECT state FROM pin_steps").fetchone()[0])
P
chk "X3 a router stop of a pin-step run: stopped" '[ "$(tail -1 "$T/x3.out")" = stopped ]'
# X4: stopped does not hold the next try (stuck does)
reset; ticks 3; rm -f "$T/remote.json" "$T/ssh.log"; rr; ticks 11
sqlx "INSERT INTO pin_steps(card,worker,started,pid,st,state,ended) VALUES(20,'claude2',1,0,0,'stopped',$(date +%s))"; rr
chk "X4 after stopped: next pin-step starts" '[ "$(grep -c "start claude2 --pin-step 20" "$T/log")" = 1 ]'
reset; ticks 3; rm -f "$T/remote.json" "$T/ssh.log"; rr; ticks 11
sqlx "INSERT INTO pin_steps(card,worker,started,pid,st,state,ended) VALUES(20,'claude2',1,0,0,'stuck',$(date +%s))"; rr
chk "X5 after stuck: still held" '[ "$(grep -c "start claude2 --pin-step 20" "$T/log")" = 0 ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
