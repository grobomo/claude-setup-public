#!/bin/bash
# Offline tests for #1486: before a fix run on red CI, the router
# merges a green main into a stale PR branch (no fix run counted);
# red again after that -> the normal fix run. Part A: the tool
# tools/update-pr-branch-if-stale with a fake gh. Part B: the router.
# U=path overrides the tool, S=path the router (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
U=${U:-"$D/tools/update-pr-branch-if-stale"}
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state" "$T/out"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }

# ---- A: the tool. Fake gh: BEHIND, MAIN (green|red|pending|none)
echo "PUBLIC_REPO=o/p" >"$T/board.env"
sh_ gh 'echo "gh $*" >>"$RT/gh.log"
case "$1 $2" in
"pr view") echo "main abc1234";;
"api repos/o/p/compare/main...abc1234") echo "$BEHIND";;
"pr update-branch") exit 0;;
"api repos/o/p/commits/main/check-runs?per_page=100")
  case $MAIN in green) printf "0\n3\n";; red) printf "1\n3\n";;
  pending) printf "2\n3\n";; none) printf "0\n0\n";; esac;;
*) exit 1;;
esac'
tool() { : >"$T/gh.log"; OUT=$(RT=$T BOARD_CONFIG=$T/board.env PATH=$T/bin:$PATH BEHIND=$1 MAIN=$2 bash "$U" 12 2>&1); RC=$?; GL=$(cat "$T/gh.log"); }
tool 3 green
chk "A1 behind + main green -> update-branch, exit 0" '[ $RC = 0 ] && [[ $GL == *"pr update-branch 12 -R o/p"* && $OUT == updated:* ]]'
tool 0 green
chk "A2 not behind -> no update, exit 1" '[ $RC = 1 ] && [[ $GL != *update-branch* && $OUT == *"not behind"* ]]'
tool 3 red
chk "A3 behind + main red -> no update" '[ $RC = 1 ] && [[ $GL != *update-branch* && $OUT == *"not green"* ]]'
tool 3 pending
chk "A4 behind + main pending -> no update" '[ $RC = 1 ] && [[ $GL != *update-branch* ]]'
tool 3 none
chk "A5 main with no checks -> no update" '[ $RC = 1 ] && [[ $GL != *update-branch* ]]'
tool x green
chk "A6 bad compare reply -> no update" '[ $RC = 1 ] && [[ $GL != *update-branch* ]]'

# ---- B: the router, fake commands (as tests/test_route_fix_cap.sh)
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
# fake tool: exit code from $RT/upd.rc
sh_ upd 'echo "upd $*" >>"$RT/log"; echo "updated: x"; exit "$(cat "$RT/upd.rc")"'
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
export EXAM=$T/exam; mkdir -p "$EXAM/results"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":["worker-ok"]}]' Queued >"$T/cards.json"
r() { OUT=$(python3 -I "$S" 2>&1); LOG=$(cat "$T/log"); }
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"%s","fix":"%s","changes":%s,"ask":"","ask_at":0}]' "$1" "$2" "${3:-false}" >"$T/prs/5"; }
fixn() { python3 -I -c 'import sqlite3,sys
print(sum(r[0] for r in sqlite3.connect(sys.argv[1]).execute("select n from fixes")))' "$T/routes.db"; }
# card 5 started, its PR open: route in review
export ROUTE_UPDATE_CMD=$T/bin/upd; echo 0 >"$T/upd.rc"
: >"$T/log"; pr h1 ""; r; sed -i 's/Queued/Now/' "$T/cards.json"; r
rm -rf "$T/proc"/*; r; : >"$T/log"
pr h1 "ci: tests"; r
chk "B1 red + stale (update ok) -> update, no fix run" '[[ $LOG == *"upd 12"* && $LOG != *start* && $OUT == *"updated from main, no fix run"* ]] && [ "$(fixn)" = 0 ]'
: >"$T/log"; pr h2 ""; r
chk "B2 next tick, CI pending: nothing" '[[ $LOG != *upd* && $LOG != *start* ]]'
: >"$T/log"; pr h2 "ci: tests"; r
chk "B3 updated head red again -> fix run 1, no 2nd update" '[[ $LOG != *upd* && $LOG == *"start claude2 5 --fix u/pull/12"* ]] && [ "$(fixn)" = 1 ]'
# after that fix run: red again, update says no -> fix run 2
rm -rf "$T/proc"/*; r; : >"$T/log"; echo 1 >"$T/upd.rc"
python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("update fixes set last=last-3000"); c.commit()' "$T/routes.db"
pr h3 "ci: tests"; r
chk "B4 not stale (tool exit 1) -> fix run 2" '[[ $LOG == *"upd 12"* && $LOG == *"start claude2 5 --fix"* && $OUT == *"no update from main"* ]] && [ "$(fixn)" = 2 ]'
# a manager "changes" ask is a real ask: no update first
rm -rf "$T/proc"/* "$T/routes.db"; : >"$T/log"; echo 0 >"$T/upd.rc"
sed -i 's/Now/Queued/' "$T/cards.json"; pr h1 ""; r; sed -i 's/Queued/Now/' "$T/cards.json"; r
rm -rf "$T/proc"/*; r; : >"$T/log"
pr h1 "ci: tests" true; r
chk "B5 red + manager ask -> no update, fix run" '[[ $LOG != *upd* && $LOG == *"start claude2 5 --fix"* ]]'
# conflict: the worker rebases, the update tool is not asked
rm -rf "$T/proc"/* "$T/routes.db"; : >"$T/log"
sed -i 's/Now/Queued/' "$T/cards.json"; pr h1 ""; r; sed -i 's/Queued/Now/' "$T/cards.json"; r
rm -rf "$T/proc"/*; r; : >"$T/log"
pr h1 conflict; r
chk "B6 conflict -> no update, fix run" '[[ $LOG != *upd* && $LOG == *"start claude2 5 --fix"* ]]'
# faked route-prs and no ROUTE_UPDATE_CMD: the real tool never runs
rm -rf "$T/proc"/* "$T/routes.db"; : >"$T/log"; unset ROUTE_UPDATE_CMD
sed -i 's/Now/Queued/' "$T/cards.json"; pr h1 ""; r; sed -i 's/Queued/Now/' "$T/cards.json"; r
rm -rf "$T/proc"/*; r; : >"$T/log"
pr h1 "ci: tests"; r
chk "B7 test env, no ROUTE_UPDATE_CMD -> off, fix run" '[[ $OUT != *"update from main"* && $LOG == *"start claude2 5 --fix"* ]]'

echo "passed $P failed $F"; [ "$F" = 0 ]
