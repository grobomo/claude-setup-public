#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #4209 (RCA 0073): a worker assigned to N with its own
# red or sent-back PR on N (or a assign-of-N card) gets one fix run on that
# PR before any new assign-step; with no such PR the assign-step starts as before.
# S=path overrides the router (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -1500}"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state/ASSIGN" "$T/out" "$T/view"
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
export ASSIGN_STEP_AFTER_MIN=10 ASSIGN_STEP_RETRY_MIN=60
TK=$STATE_DIR/router-worker-ticks.jsonl
echo 20 >"$STATE_DIR/ASSIGN/claude2"

# shellcheck disable=SC2034 # LOG is read in chk strings
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
reset() { rm -rf "$T/routes.db" "$T/proc"/* "$T/out"/* "$T/prs"/* "$T/open.json"; : >"$T/log"; }
ticks() { now=$(date +%s); : >"$TK"; for a in 11 1; do
  printf '{"t":%s,"w":"claude2","state":"assigned","why":"assigned to #20"}\n' $((now - a*60)) >>"$TK"; done; }
db() { python3 -I -c 'import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$T/routes.db" "$1"; }
q='"prio":0,"pin":false,"state":"OPEN"'
echo "[{\"number\":20,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]},{\"number\":30,\"status\":\"Now\",$q,\"labels\":[\"assign-of-20\"]}]" >"$T/cards.json"
opn() { printf '[{"number":%s,"url":"u/pull/%s","head":"h","branch":"%s/%s-x","worker":"%s","card":%s}]' "$1" "$1" "$3" "$2" "$3" "$2" >"$T/open.json"; }
red() { printf '[{"number":%s,"state":"OPEN","url":"u/pull/%s","head":"h","fix":"%s"}]' "$1" "$1" "${3:-ci: test failed}" >"$T/prs/$2"; }

reset; ticks; r
chk "N1 no open PR: assign-step as before" '[ "$(grep -c "start claude2 --assign-step 20" "$T/log")" = 1 ]'

reset; ticks; opn 9 20 claude2; red 9 20; r
chk "F1 own red assign-step PR on N: a fix run, no assign-step" '[[ $LOG == *"start claude2 20"*"u/pull/9"* ]] && [[ $LOG != *"--assign-step"* ]]'
chk "F2 logged in the tick output" '[[ $OUT == *"own PR 9 (#20) needs a fix -> fix run before any assign-step"* ]]'
chk "F3 counted by the normal fix caps" '[ "$(db "SELECT n FROM fixes WHERE pr='"'"'u/pull/9'"'"'")" = "(1,)" ]'
r
chk "F4 next tick: one run at a time, no second start" '[ "$(grep -c "^start" "$T/log")" = 1 ]'

reset; ticks; opn 11 30 claude2; red 11 30; r
chk "F5 red PR on a assign-of-N card: fix run" '[[ $LOG == *"start claude2 30"* ]] && [[ $LOG != *"--assign-step"* ]]'

reset; ticks; opn 9 20 claude2; printf '[{"number":9,"state":"OPEN","url":"u/pull/9","head":"h"}]' >"$T/prs/20"; r
chk "G1 own green PR: assign-step as before" '[[ $LOG == *"start claude2 --assign-step 20"* ]]'

reset; ticks; opn 9 77 claude2; red 9 77; r
chk "G2 red PR on an unrelated card: not this path" '[[ $OUT != *"before any assign-step"* ]]'

# #4597: under a P0 a red PR of another worker on an assign-of-N card is
# taken over by the assigned worker (own branch), with no P0 hold message
echo "[{\"number\":20,\"status\":\"Now\",$q,\"labels\":[\"worker-ok\"]},{\"number\":30,\"status\":\"Now\",$q,\"labels\":[\"assign-of-20\"]},{\"number\":9,\"status\":\"Queued\",$q,\"labels\":[\"worker-ok\"]}]" >"$T/cards.json"
p0() { printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"; }
rm -f "$STATE_DIR/P0"
reset; ticks; p0; opn 11 30 claude3; red 11 30; r
chk "T1 P0, red PR of claude3 on assign-of-N: one fix run for claude2" '[ "$(grep -c "^start claude2 30" "$T/log")" = 1 ] && [[ $LOG == *"u/pull/11"* ]]'
chk "T2 takeover logged, no P0 hold message" '[[ $OUT == *"takes over claude3'"'"'s PR 11"* && $OUT != *"held until P0"* ]]'
reset; ticks; p0; opn 11 30 claude3; red 11 30
python3 -I -c 'import sqlite3,sys,time;c=sqlite3.connect(sys.argv[1]);c.execute("CREATE TABLE IF NOT EXISTS x(a)");c.close()' "$T/routes.db"
r
chk "T3 row of that card moves to claude2" '[ "$(db "SELECT worker FROM routes WHERE card=30")" = "('"'"'claude2'"'"',)" ]'
# the owner's own review row: check() names the takeover, not the P0 wait
reset; ticks; p0; opn 11 30 claude3; red 11 30; r
sqlite3 "$T/routes.db" "UPDATE routes SET worker='claude3'" 2>/dev/null || python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute("UPDATE routes SET worker=\"claude3\", state=\"review\", pid=0");c.commit()' "$T/routes.db"
: >"$T/log"; r
chk "T5 owner row in review: takeover named, no P0 wait" '[[ $OUT != *"held until P0"* ]] && [ "$(db "SELECT worker FROM routes WHERE card=30")" = "('"'"'claude2'"'"',)" ]'
rm -f "$STATE_DIR/P0"
reset; ticks; opn 11 30 claude3; red 11 30; r
chk "T4 no P0: no takeover (owner fixes it)" '[[ $OUT != *"takes over"* ]]'
rm -f "$STATE_DIR/P0"

# #4288: route-start refuses (rc 2): the round is kept, no fix_starts row
sh_ start 'echo "route-start: #20 has a manager label" >&2; exit 2'
chmod +x "$T"/bin/*
reset; ticks; opn 9 20 claude2; red 9 20; r
chk "R1 refused start: says round kept" '[[ $OUT == *"fix start refused: route-start: #20 has a manager label (round kept)"* ]]'
chk "R2 refused start: fixes n back to 0" '[ "$(db "SELECT n FROM fixes WHERE pr='"'"'u/pull/9'"'"'")" = "(0,)" ]'
chk "R3 refused start: no fix_starts row" '[ "$(db "SELECT count(*) FROM fix_starts")" = "(0,)" ]'

echo "$P passed, $F failed"
[ "$F" = 0 ]
