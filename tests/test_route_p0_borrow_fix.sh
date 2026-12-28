#!/bin/bash
# Offline tests for #3764: a worker in p0-standby past
# P0_BORROW_AFTER_MIN runs the held red-CI fix of its own PR
# first, no borrow the same tick. S=path overrides the router.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ secretary 'exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

# card 5 (not P0) in review with a PR; optional extra card 9 = the P0 (Queued)
cards() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}%s]' "$1" "$2" >"$T/cards.json"; }
P0C=',{"number":9,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"%s","changes":false,"ask_at":%s}]' "$1" "$(date +%s)" >"$T/prs/5"; }
N7='{"number":7,"status":"Queued","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
setup() {  # MIN_IN_STANDBY: card 5 Now with red PR, card 7 Queued
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/* "$STATE_DIR"/{P0,p0-borrow.json}; : >"$T/log"
  unset P0_BORROW_AFTER_MIN ROUTE_P0_BORROW
  rm -f "$STATE_DIR/p0-standby-seen.json"
  cards Queued ""; pr ""; r; cards Now ""; r; rm -rf "$T/proc"/*; : >"$T/log"
  printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  printf '{"claude2":%s}' "$(( $(date +%s) - $1 * 60 ))" >"$STATE_DIR/p0-standby-seen.json"
  cards Now ",$N7"; pr "ci: tests"
}
setup 16; r
chk "F1 16 min standby, red PR -> fix run, no borrow" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $LOG != *"start claude2 7"* && $OUT == *"own red PR first (#3764)"* && $OUT != *"borrowed #7"* ]]'
setup 14; r
chk "F2 14 min -> held until P0, no fix run" '[[ $LOG != *--fix* && $OUT == *"held until P0 #9 ends"* ]]'
setup 16; export ROUTE_P0_BORROW=off; r
chk "F3 ROUTE_P0_BORROW=off -> held" '[[ $LOG != *--fix* && $OUT == *"held until P0 #9 ends"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
