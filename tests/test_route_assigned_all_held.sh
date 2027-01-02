#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #4874 (RCA 0217): a worker assigned to N whose open PRs
# are all held (fix cap spent) has each hold named and may start a P0 card;
# one PR the fix flow can still move, or no PR, keeps the old behaviour.
# S=path overrides the router (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -1500}"; F=$((F+1)); fi; }
mkdir -p "$T/xdg/claude-setup" "$T/bin" "$T/proc" "$T/prs" "$T/state/ASSIGN" "$T/out" "$T/view"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --open ]; then cat "$RT/open.json" 2>/dev/null || echo "[]"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; n=${!#}; n=${n##*/}; d=$RT/proc/4$n; mkdir -p "$d"
printf "4$n (a) b) S 1 4$n 4$n 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
echo "4$n 777"'
sh_ stop 'echo "stop $*" >>"$RT/log"; rm -rf "$RT/proc/$3"'
for c in act secretary unblock; do sh_ $c 'echo "act $*" >>"$RT/log"'; done
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ prview 'echo "{\"url\":\"u\",\"state\":\"OPEN\",\"mergedAt\":null,\"commits\":[{\"committedDate\":\"2020-01-01T00:00:00Z\",\"parents\":[1],\"messageHeadline\":\"x\"}]}"'
chmod +x "$T"/bin/*
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"
export BOARD_CONFIG=$T/board.env ROUTE_PRVIEW_CMD=$T/bin/prview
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
export ASSIGN_STEP_AFTER_MIN=10 ASSIGN_STEP_RETRY_MIN=60 ROUTE_ASSIGN_STEP=off
TK=$STATE_DIR/router-worker-ticks.jsonl
echo 20 >"$STATE_DIR/ASSIGN/claude2"
# shellcheck disable=SC2034 # LOG is read in chk strings
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
reset() { rm -rf "$T/routes.db" "$T/proc"/* "$T/out"/* "$T/prs"/* "$T/open.json" "$STATE_DIR/P0"; : >"$T/log"; : >"$TK"; }
p0() { echo "{\"card\":50,\"when\":\"$(date -u +%FT%TZ)\"}" >"$STATE_DIR/P0"; }
q='"prio":0,"pin":false,"state":"OPEN"'
echo "[{\"number\":20,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]},{\"number\":50,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]},{\"number\":51,\"status\":\"Queued\",$q,\"labels\":[\"worker-ok\",\"p0-of-50\"]},{\"number\":60,\"status\":\"Queued\",$q,\"labels\":[\"worker-ok\"]}]" >"$T/cards.json"
opn() { printf '[{"number":%s,"url":"u/pull/%s","head":"h","branch":"claude2/%s-x","worker":"claude2","card":%s}]' "$1" "$1" "$2" "$2" >"$T/open.json"; }
sent() { printf '[{"number":%s,"state":"OPEN","url":"u/pull/%s","head":"h","changes":true,"ask_at":5,"fix":""}]' "$1" "$1" >"$T/prs/$2"; }
used() { python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute("DELETE FROM routes");c.execute("INSERT OR REPLACE INTO fixes(pr,card,n,noted,last,head) VALUES(?,20,?,0,9,?)",(sys.argv[2],int(sys.argv[3]),"h"));c.commit()' "$T/routes.db" "$1" "$2"; }
init() { python3 -I "$S" >/dev/null 2>&1; rm -rf "$T/proc"/*; : >"$T/log"; }

reset; p0; opn 9 20; sent 9 20; init; used u/pull/9 2; r
chk "H2 all held under P0: worker starts a P0 card" '[[ $LOG == *"start claude2 51"* ]]'
chk "H3 never a non-P0 card" '[[ $LOG != *"start claude2 60"* ]]'
chk "H4 ASSIGN entry kept" '[ "$(cat "$STATE_DIR/ASSIGN/claude2")" = 20 ]'

reset; p0; opn 9 20; sent 9 20; init; used u/pull/9 1; r
chk "N1 a fix run left: not held, no P0 card" '[[ $LOG != *"start claude2 51"* ]]'

reset; p0; init; r
chk "N2 no open PR: no P0 card (0315 as before)" '[[ $LOG != *"start claude2 51"* ]]'

reset; opn 9 20; sent 9 20; init; used u/pull/9 2; r
chk "N3 no P0: held worker gets no other card" '[[ $LOG != *"start claude2 6"* ]]'
chk "H1 no P0, all held: each hold named" '[[ $OUT == *"holds: PR 9: fix cap 2 of 2"* ]]'

reset; p0; opn 9 20; sent 9 20; init; used u/pull/9 2; r
chk "H5 P0 start also names the hold" '[[ $OUT == *"PR 9: fix cap 2 of 2"* ]]'

# bare Router (no tick state), default route-prs: nothing held, no crash
cat >"$T/bare.py" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rc", sys.argv[1]); sp = importlib.util.spec_from_loader("rc", l)
m = importlib.util.module_from_spec(sp); l.exec_module(m)
R = m.Router.__new__(m.Router)
print("held" if R.all_held("claude2", 20) else "free")
PY
OUT=$(env -u ROUTE_PRS_CMD python3 -I "$T/bare.py" "$S" 2>&1)
chk "B1 bare Router: all_held false, no lookup" '[ "$OUT" = free ]'

echo "$P passed, $F failed"
[ "$F" = 0 ]
