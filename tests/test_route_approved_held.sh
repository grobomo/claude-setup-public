#!/bin/bash
# Offline tests for #1559: a PR whose head has a manager OK
# shellcheck disable=SC2120
# (REVIEW_DIR/pr-N-HEAD12.ok) is listed as approved_held in the
# heartbeat, not in "review" (which wakes the manager).
# S=path overrides the router, RP=path route-prs (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
RP=${RP:-"$D/tools/route-prs"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/prs" "$T/state"
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'if [ "$1" = --open ]; then cat "$RT/open.json" 2>/dev/null || echo "[]"; exit; fi
cat "$RT/prs/$2" 2>/dev/null || echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; d=$RT/proc/4$2; mkdir -p "$d"
printf "4$2 (a) b) S 1 4$2 4$2 0 0 0 0 0 0 0 0 0 0 0 0 0 0 777\n" >"$d/stat"
printf "%s\0" bash /x/as-claude2 route-$2 >"$d/cmdline"; echo "4$2 777"'
sh_ stop 'rm -rf "$RT/proc/$3"'
sh_ act 'echo "act $*" >>"$RT/log"'
sh_ review 'echo "review $*" >>"$RT/log"; echo "verdict: $(cat "$RT/verdict" 2>/dev/null || echo no-blocking-findings)"'
sh_ save 'echo saved'
sh_ secretary 'exit 0'
sh_ unblock 'exit 0'
chmod +x "$T"/bin/*
export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
# #1487: reviews run detached; fast fakes finish in-tick
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH
printf '#!/bin/bash\necho "nothing due"\n' >"$T/bin/nofile"; chmod +x "$T/bin/nofile"
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile  # #1272: never the real filer
export ROUTE_EXAM_AUTO=off  # #756: these tests do not sit exams
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"

W='"worker-ok"'
NOW=$(date +%s)
card() { printf '[{"number":5,"status":"%s","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$1" "$2" >"$T/cards.json"; }
r() { : >"$T/log"; OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
q() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("|".join(map(str, r)) for r in c.execute(sys.argv[2])))' "$T/routes.db" "$1"; }

H1=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
H2=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
hb() { python3 -I -c 'import json,sys
h=json.load(open(sys.argv[1]))
print(len(h["review"]), len(h.get("approved_held",[])))' "$T/state/router-heartbeat.json"; }
mkdir -p "$T/rev"; r
printf '[{"number":5,"status":"In review","prio":3,"pin":false,"state":"OPEN","labels":[%s]},{"number":6,"status":"In review","prio":3,"pin":false,"state":"OPEN","labels":[%s]}]' "$W" "$W" >"$T/cards.json"
for n in 5 6; do
  h=$H1; [ $n = 6 ] && h=$H2
  printf '[{"number":%s,"state":"OPEN","url":"u/pull/%s","head":"%s","fix":"","changes":false,"ask_at":0,"bodytag":"t"}]' $((n+7)) $((n+7)) "$h" >"$T/prs/$n"
  sql "insert or replace into routes(card, worker, started, pid, state, pr, st, miss) values($n,'claude2',0,0,'review','u/pull/$((n+7))',0,0)"
done
printf '[{"number":12,"url":"u/pull/12"},{"number":13,"url":"u/pull/13"}]' >"$T/open.json"
r
chk "H1 no OK: both PRs wait for review" '[ "$(hb)" = "2 0" ]'
printf 'manager-ok #12 %s\n' $H1 >"$T/rev/pr-12-${H1:0:12}.ok"; r
chk "H2 one OK on its head: review 1, approved_held 1" '[ "$(hb)" = "1 1" ]'
printf 'manager-ok #13 %s\n' $H2 >"$T/rev/pr-13-${H1:0:12}.ok"; r
chk "H3 OK for another head does not count" '[ "$(hb)" = "1 1" ]'
printf 'x' >"$T/rev/pr-13-${H2:0:12}.ok"; r
chk "H4 both approved: review list empty" '[ "$(hb)" = "0 2" ]'

# #1575: sent back (no push since) or a protected OK on the head:
# also not a review wait. route-prs gives the flags.
rm -f "$T"/rev/*
pj() { # CARD HEAD SENT_BACK OK_HEAD
  printf '[{"number":%s,"state":"OPEN","url":"u/pull/%s","head":"%s","fix":"","changes":false,"ask_at":0,"bodytag":"t","sent_back":%s,"ok_head":%s}]' $(($1+7)) $(($1+7)) "$2" "$3" "$4" >"$T/prs/$1"; }
pj 5 $H1 false false; pj 6 $H2 false false; r
chk "H5 no flags: both PRs wait for review" '[ "$(hb)" = "2 0" ]'
pj 5 $H1 true false; r
chk "H6 sent back, no push: left out" '[ "$(hb)" = "1 1" ]'
pj 6 $H2 false true; r
chk "H7 protected OK on head: left out" '[ "$(hb)" = "0 2" ]'
pj 5 $H2 false false; r
chk "H8 push after send-back: back in review" '[ "$(hb)" = "1 1" ]'
echo "passed $P failed $F"
[ $F = 0 ]
