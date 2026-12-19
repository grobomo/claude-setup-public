#!/bin/bash
# Offline tests for #1486: stale-branch update before a fix run (MAX_FIXES=2)
# must not strand a PR: a newer "changes" review starts one more
# run, a P0 conflict is a (bounded) rebase, a cap hit queues one
# secretary item, and merge-sweep tells the truth about it.
# S=path overrides the router, W=path the sweep (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
SW=${SW:-"$D/tools/route-merge-green-prs"}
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
sh_ secretary 'if [ "$1" = add-local ]; then echo "$*" >>"$RT/sec.log"; exit 0; fi; exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export XDG_STATE_HOME=$T/xdg  # #1363: own merge lock
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH
export ROUTE_EXAM_AUTO=off  # #756: these tests do not sit exams
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

sh_ upd 'echo "upd $*" >>"$RT/log"; cat "$RT/upd.out"'
chmod +x "$T"/bin/*
export ROUTE_UPDATE_CMD=$T/bin/upd
W='"worker-ok"'
card() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" "$2" >"$T/cards.json"; }
r() { OUT=$(python3 -I "$S" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"%s","fix":"%s","changes":false}]' "$1" "$2" >"$T/prs/5"; }
nfix() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); print(c.execute("select count(*) from fixes").fetchone()[0])' "$T/routes.db"; }
setup() { rm -rf "$T/routes.db" "$T/log" "$T/proc"/*; : >"$T/log"; echo updated >"$T/upd.out"
  card Queued "$W"; pr h1 ""; r; card Now "$W"; r; rm -rf "$T/proc"/*; r; : >"$T/log"; }

setup; pr h1 "ci: tests"; r
chk "U1 red, behind, main green -> update, no fix run" '[[ $LOG == *"upd 12"* && $LOG != *start* && $(nfix) == 0 && $OUT == *"updated from main, no fix run"* ]]'
: >"$T/log"; pr h2 "ci: tests"; r
chk "U2 red again on the new head -> fix run" '[[ $LOG != *"upd "* && $LOG == *"start claude2 5 --fix u/pull/12"* && $(nfix) == 1 ]]'
setup; echo "no: not behind main" >"$T/upd.out"; pr h1 "ci: tests"; r
chk "U3 not behind -> fix run" '[[ $LOG == *"upd 12"* && $LOG == *"start claude2 5 --fix"* ]]'
setup; echo "no: main checks not green" >"$T/upd.out"; pr h1 "ci: tests"; r
chk "U4 main red -> fix run" '[[ $LOG == *"start claude2 5 --fix"* ]]'
setup; pr h1 conflict; r
chk "U5 conflict is no stale-branch case -> no update" '[[ $LOG != *"upd "* && $LOG == *"start claude2 5 --fix"* ]]'
setup; sh_ upd 'exit 1'; chmod +x "$T/bin/upd"; pr h1 "ci: tests"; r
chk "U6 update command fails -> fix run goes on" '[[ $LOG == *"start claude2 5 --fix"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
