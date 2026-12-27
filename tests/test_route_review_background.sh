#!/bin/bash
# Offline tests for #1487: the router starts the PR review in the
# background and returns; a later tick reads the verdict.
# S=path overrides the router (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
export ROUTE_NO_SYSTEMD_RUN=1  # #2513: no real units in tests
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'pkill -f "$T/bin/review"; rm -rf "$T"' EXIT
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
# #1487: no ROUTE_REVIEW_WAIT here: the real detached path
export ROUTE_REVIEW_JOBS=$T/jobs ROUTE_REVIEW_CMD=$T/bin/review
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
export REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv ROUTE_WORKERS=claude2
export ROUTE_OUT=$T/out PATH=$T/bin:$PATH ROUTE_EXAM_AUTO=off
export EXAM=$T/exam; mkdir -p "$EXAM/results" "$T/out"
printf 's\t1\tclaude2\tpass=yes\t5s\tpassed 3 failed 0\n' >"$EXAM/results/results.tsv"
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
echo '[{"number":5,"status":"Done","prio":3,"pin":false,"state":"OPEN","labels":[]}]' >"$T/cards.json"
echo '[{"number":70,"url":"u/pull/70","head":"h7","branch":"claude3/7-x","worker":"claude3","card":7,"bodytag":"t7"}]' >"$T/open.json"
r() { OUT=$(python3 -I "$S" 2>&1); }
q() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("|".join(map(str, r)) for r in c.execute(sys.argv[2])))' "$T/routes.db" "$1"; }
nrev() { pgrep -fxc "/bin/bash $T/bin/review 70" || true; }
# fake review: waits for $T/go (up to 600 s), then a verdict
sh_ review 'echo "review $*" >>"$RT/log"; i=0
while [ ! -f "$RT/go" ] && [ $i -lt 6000 ]; do sleep 0.1; i=$((i+1)); done
echo "verdict: changes"'
chmod +x "$T/bin/review"; : >"$T/log"

T0=$(date +%s); r; T1=$(date +%s)
chk "G1 slow review: tick ends in < 30 s" '[ $((T1-T0)) -lt 30 ]'
chk "G2 ...row is pending" '[ "$(q "select verdict from reviews")" = pending ]'
chk "G3 ...says it runs in the background" '[[ $OUT == *"started in the background"* ]]'
r; r
chk "G4 two more ticks: still one review process" '[ "$(nrev)" = 1 ] && [ "$(grep -c "review 70" "$T/log")" = 1 ]'
chk "G5 ...tick says it is running" '[[ $OUT == *"runs in the background"* ]]'
# lock holder still running past REVIEW_TIMEOUT+120: no restart
python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("update reviews set at=at-5000"); c.commit()' "$T/routes.db"
r
chk "G5b slow review past the timeout, lock held: still running, no restart" '[[ $OUT == *"runs in the background"* ]] && [ "$(nrev)" = 1 ] && [ "$(grep -c "review 70" "$T/log")" = 1 ]'
: >"$T/go"
timeout 20 bash -c 'until ls "$0"/*.rc >/dev/null 2>&1; do sleep 0.1; done' "$T/jobs"
r
chk "G6 verdict written between ticks: picked up" '[ "$(q "select rc,verdict,tries from reviews")" = "0|changes|1" ]'
chk "G7 ...posted once" '[ "$(grep -c "act reviewpost 70" "$T/log")" = 1 ]'
r
chk "G8 next tick: no double verdict, no new review" '[ "$(grep -c "act reviewpost 70" "$T/log")" = 1 ] && [ "$(grep -c "review 70" "$T/log")" = 1 ] && [ "$(q "select tries from reviews")" = 1 ]'
# lost job: pending row, no rc, no lock holder, past the timeout
python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("update reviews set verdict=\"pending\", at=at-5000"); c.commit()' "$T/routes.db"
r
chk "G9 lost review (past the hour gap): restarted, not stuck" '[[ $OUT == *"lost"* && $OUT == *"started in the background"* ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
