#!/bin/bash
# Offline tests for #1542: under P0 a p0-standby worker runs the send-back fix of its
# own ORPHAN PR (open PR on its branch, no route row). S=path overrides the router (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --open ]; then cat "$RT/open.json"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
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

r() { OUT=$(python3 -I "$S" "$@" 2>&1); LOG=$(cat "$T/log"); }
setup() {  # WORKER CHANGES FIX [P0CARDEXTRA]
  rm -rf "$T/routes.db" "$T/log" "$T/proc"/*; : >"$T/log"
  printf '[{"number":12,"url":"u/pull/12","head":"h1","branch":"%s/5-x","worker":"%s","card":5,"bodytag":"t"}]' "$1" "$1" >"$T/open.json"
  printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"%s","changes":%s,"ask_at":%s}]' "$3" "$2" "$(date +%s)" >"$T/prs/5"
  printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
  cards "$4"
}
# P0 card 9 is Now (active, nothing for a worker to start)
cards() { printf '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' >"$T/cards.json"; }
setup claude2 true ""
r
chk "O1 orphan, changes, own worker standby -> fix run + log" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $OUT == *"claude2: standby-fix orphan PR 12 (#5)"* ]]'
chk "O1b route row made" '[[ -n $(python3 -I -c "import sqlite3,sys;print(sqlite3.connect(sys.argv[1]).execute(\"select 1 from routes where card=5\").fetchone() or \"\")" "$T/routes.db") ]]'
setup claude2 false ""
r
chk "O2 changes false -> no run" '[[ $LOG != *--fix* && $OUT != *standby-fix* ]]'
setup claude2 true "ci: tests"
r
chk "O2b red CI -> no run" '[[ $LOG != *--fix* ]]'
setup claude3 true ""
r
chk "O3 other worker's PR -> no run" '[[ $LOG != *--fix* && $OUT != *standby-fix* ]]'
setup claude2 true ""
r --dry-run
chk "O4 dry run shows the line, starts nothing" '[[ $OUT == *"claude2: standby-fix orphan PR 12 (#5)"* && $LOG != *start* ]]'
# #1649: approved + conflicting orphan PR, card 5 Queued with worker-ok
q5=',{"number":5,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
cards() { printf '[{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}%s]' "$1" >"$T/cards.json"; }
mkdir -p "$T/rev"; okf=$T/rev/pr-12-h1h1h1h1h1h1.ok
setc() { setup claude2 false conflict "$1"; sed -i 's/"h1"/"h1h1h1h1h1h1"/g' "$T/open.json" "$T/prs/5"; }
setc "$q5"; : >"$okf"; r
chk "A1 approved conflict, Queued worker-ok -> adopt + fix run" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $OUT == *"adopt under P0: conflict rebase only (#1649)"* ]]'
setc "$q5"; rm -f "$okf"; r
chk "A2 not approved -> not adopted" '[[ $LOG != *--fix* && $OUT != *adopt* ]]'
setc ""; : >"$okf"; r
chk "A3 card not Queued -> not adopted" '[[ $LOG != *--fix* && $OUT != *adopt* ]]'
setup claude2 false "ci: tests" "$q5"; sed -i 's/"h1"/"h1h1h1h1h1h1"/g' "$T/open.json" "$T/prs/5"; r
chk "A4 red checks, approved -> held" '[[ $LOG != *--fix* && $OUT != *adopt* ]]'
setc "$q5"
printf '[{"number":9,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}%s]' "$q5" >"$T/cards.json"; r
chk "A5 P0 card startable -> P0 card wins" '[[ $LOG == *"start claude2 9"* && $OUT != *adopt* ]]'
rm -f "$okf"
# #1791: send-back + conflict on an orphan PR, no worker-ok, no approval
setup claude2 true conflict; r
chk "C1 changes + conflict -> fix run + log" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $OUT == *"standby-fix orphan PR 12 (#5): conflict and changes"* ]]'
setup claude3 true conflict; r
chk "C2 changes + conflict, other worker -> no run" '[[ $LOG != *--fix* && $OUT != *standby-fix* ]]'
# #4873: worker has a startable P0 card AND its own orphan PR has changes + conflict
# -> the fix run goes first, the new card waits
q9='[{"number":9,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}]'
setup claude2 true conflict; printf '%s' "$q9" >"$T/cards.json"; r
chk "F1 new P0 card + own PR changes+conflict -> fix run first" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $LOG != *"start claude2 9"* ]]'
# no P0 at all: same rule
setup claude2 true ""; rm -f "$STATE_DIR/P0"; printf '%s' "${q9/\"prio\":0/\"prio\":2}" >"$T/cards.json"; r
chk "F2 no P0, new card + own PR changes -> fix run first" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $LOG != *"start claude2 9"* ]]'
setup claude2 false "ci: tests"; printf '%s' "$q9" >"$T/cards.json"; r
chk "F3 own PR only red CI -> new card starts" '[[ $LOG == *"start claude2 9"* && $LOG != *--fix* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
