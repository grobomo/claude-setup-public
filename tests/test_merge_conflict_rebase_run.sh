#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings; r() sets globals the checks read
. "$(dirname "$0")/lib/hermetic-header.sh"
# Offline tests for #4676 (RCA 0162): a conflicting PR with its fix cap and
# rebases used up gets one rebase-only run per new main head (own cap of 3),
# then a planner backlog entry, never a secretary item.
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
sh_ secretary 'if [ "$1" = add-local ]; then echo "$*" >>"$RT/sec.log"; exit 0; fi; exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export XDG_STATE_HOME=$T/xdg  # #1363: own merge lock
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
# #1487: reviews run detached; fast fakes finish in-tick
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export ROUTE_MAIN_CMD=$T/bin/mainhead PLANNER_BACKLOG=$T/backlog.md
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH
printf '#!/bin/bash\necho "nothing due"\n' >"$T/bin/nofile"; chmod +x "$T/bin/nofile"
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile  # #1272: never the real filer
export ROUTE_PROPOSE_ADD_WORKER=off ROUTE_ASSIGNMENT_CHECK=off  # #2466: no spawn per run
export ROUTE_EXAM_AUTO=off  # #756: these tests do not sit exams
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

W='"worker-ok"'
card() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" "$2" >"$T/cards.json"; }
r() { OUT=$(python3 -I "$S" 2>&1); RC=$?; LOG=$(cat "$T/log"); SEC=$(cat "$T/sec.log" 2>/dev/null); }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
fx() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s" % r for r in c.execute("select n,noted from fixes")), "rb=" + ",".join(str(r[0]) for r in c.execute("select n from rebases")))' "$T/routes.db"; }
# pr FIX ASK_AT: open PR 12, head h1, a "changes" review at ASK_AT
pr() { printf '[{"number":12,"state":"OPEN","url":"u/pull/12","head":"h1","fix":"%s","changes":%s,"ask":"rebase","ask_at":%s}]' \
  "$1" "$([ "${2:-0}" = 0 ] && echo false || echo true)" "${2:-0}" >"$T/prs/5"; }
# setup LABELS FIXN: route 5 in review, fix runs used
setup() {
  rm -rf "$T/routes.db" "$T/log" "$T/sec.log" "$T/proc"/* "$STATE_DIR/P0"; : >"$T/log"
  card Queued "$1"; pr ""; r; card Now "$1"; r
  rm -rf "$T/proc"/*; r; : >"$T/log"; rm -f "$T/sec.log"
  sql "insert or replace into fixes(pr,card,n,noted,last,head) values('u/pull/12',5,$2,0,$(( $(date +%s) - 3000 )),'h1')"
}
NOW=$(date +%s)
printf '#!/bin/bash\ncat "$RT/main"\n' >"$T/bin/mainhead"; chmod +x "$T/bin/mainhead"
lr() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s" % r for r in c.execute("select n,main from late_rebases")))' "$T/routes.db"; }
again() { rm -rf "$T/proc"/*; : >"$T/log"; sql "update fixes set last=last-900"; r; [[ $LOG == *start* ]] || r; }  # a run in flight ends on the first tick
BL() { cat "$T/backlog.md" 2>/dev/null; }

# fix cap used (2), rebases used (3), conflict
setup "$W" 2; sql "insert into rebases(pr,n) values('u/pull/12',3)"; pr conflict
echo m1 >"$T/main"; r
chk "L1 capped conflict, new main head -> one rebase-only run" '[[ $LOG == *"start claude2 5 --fix u/pull/12"* && $OUT == *"rebase-only run 1 of 3"* && $(fx) == "2:0 rb=3" && $(lr) == "1:m1" ]]'
again
chk "L2 same main head -> no run, no item, no card" '[[ $LOG != *start* && -z $SEC && -z $(BL) && $(lr) == "1:m1" ]]'
echo m2 >"$T/main"; again
chk "L3 main moved -> second rebase-only run" '[[ $LOG == *"start claude2 5 --fix"* && $(lr) == "2:m2" ]]'
echo m3 >"$T/main"; again; echo m4 >"$T/main"; again
chk "L4 late cap used (3 runs): no 4th run, one planner entry, no secretary item" '[[ $LOG != *start* && $(lr) == "3:m3" && -z $SEC && $(BL) == *"## late-rebase-pr12-h1"* && $(grep -c "^## late-rebase" "$T/backlog.md") == 1 ]]'
echo m5 >"$T/main"; again
chk "L5 later ticks: still no run, no 2nd entry, no item" '[[ $LOG != *start* && -z $SEC && $(grep -c "^## late-rebase" "$T/backlog.md") == 1 ]]'

# red CI at the cap is not a conflict: old path, secretary item, no late run
rm -f "$T/backlog.md"; setup "$W" 2; sql "insert into rebases(pr,n) values('u/pull/12',3)"; pr "ci: tests"; echo m9 >"$T/main"; r
chk "L6 red CI at cap: no late run, secretary item as before" '[[ $LOG != *start* && $SEC == *"fix cap hit"* && -z $(BL) ]]'

# main head unknown: hold quietly (no run, no item, no card)
rm -f "$T/backlog.md"; setup "$W" 2; sql "insert into rebases(pr,n) values('u/pull/12',3)"; pr conflict
printf '#!/bin/bash\nexit 1\n' >"$T/bin/mainhead"; r
chk "L7 main head unreadable: nothing happens" '[[ $LOG != *start* && -z $SEC && -z $(BL) ]]'

# a late run given back (usage limit) frees the round and the main head
printf '#!/bin/bash\ncat "$RT/main"\n' >"$T/bin/mainhead"; echo m1 >"$T/main"; setup "$W" 2
sql "insert into rebases(pr,n) values('u/pull/12',3)"; pr conflict; r
rm -rf "$T/proc"/*; : >"$T/log"; rm -rf "$STATE_DIR/LIMIT-ONE"
printf '{"result":"You have hit your weekly limit"}' >"$T/out/5.out"; r
chk "L8 late run hit the usage limit: given back (n 0, main cleared)" '[[ $(lr) == "0:" ]]'
