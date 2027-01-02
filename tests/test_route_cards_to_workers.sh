#!/bin/bash
# Offline tests for tools/route-cards-to-workers (#239). Board,
# PRs, worker start/stop and /proc are fakes in a temp dir.
# S=path overrides the script (mutation checks).
# ROUTE_TEST_ONLY=part3 runs one part (main part2..part6 timeout);
# unset runs all. Each part prints its seconds (#2187).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
export ROUTE_NO_SYSTEMD_RUN=1  # #2513: no real units in tests
export ROUTE_ENDED_PR_DELAY=0  # #3852: no wait between the run-end PR lookups
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $2"; F=$((F+1)); }
want() { [ -z "${ROUTE_TEST_ONLY:-}" ] || [ "$ROUTE_TEST_ONLY" = "$1" ]; }
RAN=""; tm=$SECONDS
stamp() { want "$1" && { RAN="$RAN $1"; echo "TIME  $1 $((SECONDS-tm))s"; }; }
chk() { if eval "$2"; then ok "$1"; else no "$1" "$OUT"; fi; }

mkdir -p "$T/bin" "$T/proc" "$T/prs"
cat >"$T/bin/cards" <<'EOF'
#!/bin/bash
[ -e "$RT/stop-mid" ] && : >"$STATE_DIR/STOP-ALL"
cat "$RT/cards.json"
EOF
cat >"$T/bin/prs" <<'EOF'
#!/bin/bash
[ -e "$RT/prsfail-$2" ] && { echo "HTTP 504" >&2; exit 1; }
# #2062: $RT/prs-stale-N: a cached (non-0 TTL) ask sees no PR yet
[ -e "$RT/prs-stale-$2" ] && [ "$ROUTE_PRS_CACHE_TTL" != 0 ] && { echo '[]'; exit 0; }
# #3852: $RT/prs-late-N holds a count: that many fresh asks still see no PR
if [ -e "$RT/prs-late-$2" ] && [ "$ROUTE_PRS_CACHE_TTL" = 0 ]; then
  n=$(cat "$RT/prs-late-$2")
  [ "$n" -gt 0 ] && { echo $((n-1)) >"$RT/prs-late-$2"; echo "ask $2" >>"$RT/asks"; echo '[]'; exit 0; }
fi
cat "$RT/prs/$2" 2>/dev/null || echo '[]'
EOF
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $*" >>"$RT/log"
[ -e "$RT/start-fails" ] && exit 1
[ -e "$RT/fail-$2" ] && exit 2
mkproc "4$2" 777 "4$2" bash /x/as-claude2 "route-$2"; echo "4$2 777"
EOF
cat >"$T/bin/stop" <<'EOF'
#!/bin/bash
[ "$1" = --reap ] && { echo "reap $2 $3 $4" >>"$RT/log"; echo "reaped 2"; exit 0; }
echo "stop $1 $2 $3 $4" >>"$RT/log"; rm -rf "$RT/proc/$3"
EOF
# mkproc PID START [PGID [CMDLINE...]]: fake /proc entry in the
# real stat layout (field 22 = start time, 5 = process group).
cat >"$T/bin/mkproc" <<'EOF'
#!/bin/bash
d=$RT/proc/$1; mkdir -p "$d"; g=${3:-$1}
printf '%s (a) b) S 1 %s %s %s %s\n' "$1" "$g" "$g" \
  "0 0 0 0 0 0 0 0 0 0 0 0 0 0 0" "$2" >"$d/stat"
rm -f "$d/cmdline"
[ $# -gt 3 ] && printf '%s\0' "${@:4}" >"$d/cmdline"
exit 0
EOF
cat >"$T/bin/save" <<'EOF'
#!/bin/bash
echo "save $*" >>"$RT/log"
[ -e "$RT/save-fails" ] && { echo "boom" >&2; exit 1; }
echo "saved: pushed 1 commit(s) to $1/$2-x"
EOF
cat >"$T/bin/review" <<'EOF'
#!/bin/bash
echo "review $*" >>"$RT/log"
# "kill": the review is killed mid-run (#1487: its parent is timeout)
[ -f "$RT/review.kill" ] && kill -9 "$PPID"
V=$(cat "$RT/review.verdict" 2>/dev/null || echo changes)
echo "verdict: $V"; exit "$(cat "$RT/review.rc" 2>/dev/null || echo 0)"
EOF
cat >"$T/bin/act" <<'EOF'
#!/bin/bash
echo "act $*" >>"$RT/log"
[ -e "$RT/actfail-$1" ] && { echo refused >&2; exit 1; }
exit 0
EOF
# #437: `secretary held WORKER`: card numbers from $RT/held (none: no file)
# #467: add-local calls go to $RT/sec.log ($RT/sec-fails: exit 1)
cat >"$T/bin/secretary" <<'XEOF'
#!/bin/bash
if [ "$1" = add-local ]; then
  [ -e "$RT/sec-fails" ] && exit 1
  echo "$*" >>"$RT/sec.log"; exit 0; fi
cat "$RT/held" 2>/dev/null; exit 0
XEOF
cat >"$T/bin/board" <<'XEOF'
#!/bin/bash
{ printf 'board'; printf ' [%s]' "$@"; echo; } >>"$RT/log"
[ -e "$RT/board-fails" ] && exit 1
N=$(( $(grep -c '^board' "$RT/log") + 100 )); echo "Queued: #$N $3"
XEOF
export ROUTE_BOARD_CMD=$T/bin/board
export ROUTE_PR_FILES_CMD="echo []"  # #1593: no open PR files
# #554: fake tools/as-worker: logs "aw USER STEP", runs the command with
# HOME=$RT/home/USER (stdin passes through); $RT/aw-fail-clear: clear fails.
cat >"$T/bin/as-worker" <<'XEOF'
#!/bin/bash
echo "aw $1 $2" >>"$RT/log"
[ "$2" = p0-notice-clear ] && [ -e "$RT/aw-fail-clear" ] && exit 1
u=$1; shift 2; mkdir -p "$RT/home/$u"; HOME=$RT/home/$u exec "$@"
XEOF
chmod +x "$T"/bin/*
export AS_WORKER=$T/bin/as-worker
export ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off  # #3423: never start the real planner
# #445: no real unblock tool (it would call gh); a stub per test
cat >"$T/bin/unblock" <<'XEOF'
#!/bin/bash
echo "unblock $*" >>"$RT/unblock.log"
cat "$RT/unblock-out" 2>/dev/null; exit "$(cat "$RT/unblock-rc" 2>/dev/null || echo 0)"
XEOF
chmod +x "$T/bin/unblock"; export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
# #1487: reviews run detached; fast fakes finish in-tick
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export REVIEW_DIR=$T/rev ROUTE_ACT_CMD=$T/bin/act ROUTE_LIMITS=$T/limits.csv
export ROUTE_MAX_5H=80  # default is off (#612); test the gate itself
export ROUTE_EXAM_AUTO=off  # #756: only the EX tests sit exams
export ROUTE_PROPOSE_ADD_WORKER=off  # #1355: no propose-add-worker spawn per run
export ROUTE_P0_SPLIT=off  # #556: the split tests turn it on
export ROUTE_P0_GRACE_S=0  # #555: no wait; the G tests set it
export ROUTE_WORKERS=claude2 ROUTE_OUT=$T/out PATH=$T/bin:$PATH
export STATE_DIR=$T/state ROUTE_SECRETARY_DB=$T/state/secretary.db; mkdir -p "$T/state"  # #4590
# #1272: the buffer step files on any short queue; never the real
# filer or planner. "nothing due" keeps the old tests' logs empty.
printf '#!/bin/bash\necho "nothing due"\n' >"$T/bin/nofile"
chmod +x "$T/bin/nofile"
export ROUTE_STANDING_CMD=$T/bin/nofile ROUTE_PLANNER_CMD=$T/bin/nofile
# #408 exam passes: claude2-4 pass, claude5 has no row. The fake hint
# command prints the word in $RT/hint-N (none: no hint, "fail": exit 1).
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3 claude4; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
cat >"$T/bin/hint" <<'XEOF'
#!/bin/bash
echo "hint $*" >>"$RT/log"
[ "$(cat "$RT/hint-$2" 2>/dev/null)" = fail ] && exit 1
cat "$RT/hint-$2" 2>/dev/null; exit 0
XEOF
chmod +x "$T/bin/hint"; export ROUTE_HINT_CMD="$T/bin/hint --hint"
# #993 fake: card N needs the browser check if $RT/browser-N exists
printf '#!/bin/bash\necho "browser $2" >>"$RT/log"\n[ -e "$RT/browser-$2" ] && echo browser\nexit 0\n' >"$T/bin/browser"
chmod +x "$T/bin/browser"; export ROUTE_BROWSER_CMD="$T/bin/browser --browser"
# #877 fake: paths in card N's Plan = lines of $RT/files-N ("fail": exit 1)
cat >"$T/bin/files" <<'XEOF'
#!/bin/bash
echo "files $*" >>"$RT/log"
[ "$(cat "$RT/files-$2" 2>/dev/null)" = fail ] && exit 1
cat "$RT/files-$2" 2>/dev/null; exit 0
XEOF
chmod +x "$T/bin/files"; export ROUTE_FILES_CMD="$T/bin/files --files"
export ROUTE_FLAGS=$T/state/flags.jsonl
# #2017 fake claim gate: reads the message on stdin; refuses when $RT/gate-refuse exists
cat >"$T/bin/gate" <<'XEOF'
#!/bin/bash
echo "gate $1: $(cat)" >>"$RT/log"
[ -e "$RT/gate-refuse" ] && { echo "refused by the evidence gate: no Evidence part" >&2; exit 2; }
exit 0
XEOF
chmod +x "$T/bin/gate"; export ROUTE_CLAIM_GATE_CMD=$T/bin/gate
mkdir -p "$T/out"
# host load/memory (#373): healthy fakes, so the real host never matters
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
host() { printf 'MemTotal: 2000000 kB\nMemAvailable: %s kB\n' "$1" >"$T/meminfo"
  echo "$2 1.00 1.00 1/200 999" >"$T/loadavg"; }
host 1000000 0.50

reset() { rm -f "$STATE_DIR/split-empty.json" "$STATE_DIR/cards-json-cache.json" "$T/state/flag-retry.json" "$T/unblock.log" "$STATE_DIR/P0" "$STATE_DIR/P0-stale" "$T"/actfail-* "$T"/prsfail-* "$T/state/flags.jsonl" "$T/routes.db" "$T/log" "$T/start-fails" "$T/save-fails" "$T/state/claude-work.log" "$T"/fail-* "$T/review.rc" "$T/review.verdict" "$T"/hint-* "$T"/files-*
  rm -rf "$T/proc"/* "$T/prs"/* "$T/out"/*; : >"$T/log"; : >"$T/limits.csv"; }
card() { # N STATUS PRIO LABELS(comma) [STATE]
  printf '{"number":%s,"status":"%s","prio":%s,"pin":false,"state":"%s","labels":[%s]}' \
    "$1" "$2" "$3" "${5:-OPEN}" "$4"; }
cards() { local IFS=,; echo "[$*]" >"$T/cards.json"; }
W='"worker-ok"'
tcard() { # N STATUS PRIO LABELS STATE TITLE
  printf '{"number":%s,"status":"%s","prio":%s,"pin":false,"state":"%s","labels":[%s],"title":"%s"}' \
    "$1" "$2" "$3" "$5" "$4" "$6"; }
MGR='"manager"'  # #830: held for the manager
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
rows() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s"%r for r in c.execute("select card,worker,state from routes order by card")))' "$T/routes.db"; }
sql() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$T/routes.db" "$1"; }
age() { sql "update routes set started=started-700"; }

# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/route-parts/common.sh"
if want main; then  # #2187: ROUTE_TEST_ONLY=main runs this block only
tm=$SECONDS
# A: assignment
# #1708: the done marker of move-manager-cards lifts the hold
reset; cards "$(card 7 Queued 0 "$MGR")"; : >"$STATE_DIR/manager-cards-moved"
r; rm -f "$STATE_DIR/manager-cards-moved"
chk "A0b #1708 marker present: manager-labelled card is routed" '[[ $LOG == *"start claude2 7"* ]] && [[ $OUT != *"held: manager label"* ]]'
reset; cards "$(card 7 Queued 0 "$MGR")"; r
chk "A0c #1708 no marker: card still held" '[[ $LOG != *" 7"* ]] && [[ $OUT == *"#7 P0 held: manager label"* ]]'
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")" "$(card 7 Queued 0 "$MGR")"
r
chk "A1 idle worker gets top card (prio); manager card skipped (#830)" '[[ $OUT == *"claude2: gets #6"* ]] && [[ $LOG == *"start claude2 6"* ]]'
chk "A2 manager-labelled card never routed" '[[ $LOG != *" 7"* ]]'
chk "A3 card to Now (status line), no routine note (#267)" '[[ $LOG == *"act now 6 claude2"* && $LOG != *"act note 6"* && $LOG != *"move 6 Now"* ]]'
chk "A4 row written running" '[ "$(rows)" = "6:claude2:running" ]'
cards "$(card 5 Queued 3 "$W")" "$(card 6 Now 1 "$W")"; r
chk "A5 busy worker gets nothing more" '[ "$(grep -c "^start" "$T/log")" = 1 ]'

reset; cards "$(card 5 Queued 3 "$W")"; r --dry-run
chk "A6 dry-run: prints, starts nothing, no row" '[[ $OUT == *"gets #5"* ]] && [ -z "$LOG" ] && [ -z "$(rows)" ] && ! tail -1 "$T/state/flags.jsonl" | grep -q refused'

reset; cards "$(card 5 Now 3 "$W")" "$(card 8 Queued 3 "$W" CLOSED)"; r
chk "A7 only Queued+open cards" '[[ $OUT == *"no startable card"* ]] && [ -z "$LOG" ]'

reset; cards "$(card 5 Queued 3 "$W")"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "A8 limits high -> no start" '[[ $OUT == *"limits high"* ]] && [ -z "$LOG" ]'
chk "A8b limits beat lists the Queued worker-ok card (#614)" 'grep -q "\"queued_ok\": \[5\]" "$T/state/router-heartbeat.json"'
echo "$(( $(date +%s) - 7200 )),85,10,0" >"$T/limits.csv"; r
chk "A9 stale limit row ignored" '[[ $LOG == *"start claude2 5"* ]]'
# #1426: "startable" = routable(): blocked, parent (sub-card in Now)
# and manager cards are not startable, so NO CARDS stays quiet
reset; cards "$(card 5 Queued 3 '"blocked","worker-ok"')" "$(tcard 6 Queued 3 "$W" OPEN parent)" "$(tcard 9 Now 3 "$MGR" OPEN 'sub (part of #6)')" "$(card 7 Queued 0 "$MGR")"; r
chk "A8c only blocked/parent/manager Queued: startable [] (#1426)" 'grep -q "\"startable\": \[\]" "$T/state/router-heartbeat.json"'
reset; cards "$(card 5 Queued 3 "$W")"; n=$(date +%s)
printf '%s,85,10,0\n%s,,50,0\n' "$n" "$n" >"$T/limits.csv"; r
chk "A9b empty percent at reset: last good row used (no crash)" '[[ $OUT == *"limits high"* ]] && [ -z "$LOG" ]'
host 200000 0.5; reset; cards "$(card 5 Queued 3 "$W")"; r
chk "A9c low memory -> no start" '[[ $OUT == *"low on memory (195 MB"* ]] && [ -z "$LOG" ]'
host 1000000 50; r
chk "A9d high load -> no start" '[[ $OUT == *"load high (50.0)"* ]] && [ -z "$LOG" ]'
rm -f "$T/meminfo"; r
chk "A9e unreadable host files -> fails open, starts" '[[ $LOG == *"start claude2 5"* ]]'
host 1000000 0.5

reset; cards "$(card 5 Queued 3 "$W")"; touch "$T/start-fails"; r
chk "A10 start fails -> row freed" '[[ $OUT == *"start failed"* ]] && [ -z "$(rows)" ]'
rm -f "$T/start-fails"; printf '#!/bin/bash\necho 4\n' >"$T/bin/start2"; chmod +x "$T/bin/start2"
OUT=$(ROUTE_START_CMD=$T/bin/start2 python3 -I "$S" 2>&1)
chk "A11 start prints no start time -> no row" '[[ $OUT == *"start failed"* ]] && [ -z "$(rows)" ]'
# #239: a card that will not start (no Plan) must not block the queue
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")"; touch "$T/fail-6"; r
chk "A12 top card fails -> same run starts the next" '[[ $OUT == *"#6: start failed"* ]] && [ "$(rows)" = "5:claude2:running" ] && [[ $LOG == *"act now 5 claude2"* ]]'
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")"; touch "$T/fail-5" "$T/fail-6"; r
chk "A13 all fail -> each tried once, no row" '[ "$(grep -c "^start" "$T/log")" = 2 ] && [ -z "$(rows)" ] && [ $RC = 0 ]'

# B: two parallel runs -> one assignment
reset; cards "$(card 5 Queued 3 "$W")"
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $1 $2" >>"$RT/log"; sleep 1; mkproc "4$2" 777 "4$2" bash /x/as-claude2 "route-$2"; echo "4$2 777"
EOF
python3 -I "$S" >"$T/o1" 2>&1 & python3 -I "$S" >"$T/o2" 2>&1; wait
OUT=$(cat "$T/o1" "$T/o2")
chk "B1 parallel runs: one start" '[ "$(grep -c "^start" "$T/log")" = 1 ] && [[ $OUT == *"another route run"* ]]'
write_final_start  # #2187: also run before each part (common.sh)

# C: life cycle of a route
reset; cards "$(card 5 Queued 3 "$W")" "$(card 9 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 3 "$W")"
rm -rf "$T/proc/45"; echo '[{"number":12,"state":"OPEN","url":"u12"}]' >"$T/prs/5"; : >"$T/log"; r
# #275: a PR waiting for my review does not keep the worker idle
chk "C1 done + PR -> review, same run takes next card" '[ "$(rows)" = "5:claude2:review 9:claude2:running" ] && [[ $LOG == *"start claude2 9"* ]]'
# #1561: a held label on a card with an open PR keeps its review route
cards "$(card 5 Verify 3 "$MGR")" "$(card 9 Now 3 "$W")"; : >"$T/log"; r
chk "C1b #1561 review route kept when card is held, worker took card 9" '[ "$(rows)" = "5:claude2:review 9:claude2:running" ] && [[ $LOG != *"act release 5"* ]]'
echo '[{"number":12,"state":"CLOSED","url":"u12"}]' >"$T/prs/5"
cards "$(card 5 Verify 3 "$W")" "$(card 9 Now 3 "$W")"; : >"$T/log"; r
chk "C2 PR closed -> review row freed, run kept" '[ "$(rows)" = "9:claude2:running" ] && [[ $LOG != *"start"* ]]'
# #275: cap on PRs waiting for my review (ROUTE_MAX_OPEN_PRS)
reset; cards "$(card 9 Queued 3 "$W")"; r; : >"$T/log"
sql "update routes set state='review'"
for n in 6 7 9; do echo '[{"number":1'$n',"state":"OPEN","url":"u1'$n'"}]' >"$T/prs/$n"; done
for n in 6 7; do sql "insert into routes (card,worker,state,started) select $n,worker,'review',started from routes where card=9"; done
cards "$(card 6 Verify 3 "$W")" "$(card 7 Verify 3 "$W")" "$(card 9 Verify 3 "$W")" "$(card 4 Queued 3 "$W")"; ROUTE_MAX_OPEN_PRS=3 r
chk "C2b 3 PRs in review -> no new card" '[[ $OUT == *"3 PRs wait for my review"* ]] && [[ $LOG != *start* ]]'
chk "C2d heartbeat says cap (#275 alarm)" 'grep -q '"'"'"state": "cap"'"'"' "$T/state/router-heartbeat.json"'
cards "$(card 6 Verify 3 "$W")" "$(card 7 Verify 3 "$W")" "$(card 9 Verify 3 "$W")" "$(card 4 Queued 3 "$W")"; ROUTE_MAX_OPEN_PRS=4 r
chk "C2c cap 4 -> new card starts" '[[ $LOG == *"start claude2 4"* ]]'
# #1174: no default cap; 0 = unlimited; a cap of 2 holds with 3 PRs
sql "delete from routes where card=4"
cards "$(card 6 Verify 3 "$W")" "$(card 7 Verify 3 "$W")" "$(card 9 Verify 3 "$W")" "$(card 4 Queued 3 "$W")"; : >"$T/log"; ROUTE_MAX_OPEN_PRS=2 r
chk "C2e cap 2, 3 PRs in review -> held" '[[ $OUT == *"cap 2"* && $LOG != *start* ]]'
for n in 3 8; do echo '[{"number":2'$n',"state":"OPEN","url":"u2'$n'"}]' >"$T/prs/$n"; sql "insert into routes (card,worker,state,started) select $n,worker,'review',started from routes where card=9"; done
cards "$(card 6 Verify 3 "$W")" "$(card 7 Verify 3 "$W")" "$(card 9 Verify 3 "$W")" "$(card 3 Verify 3 "$W")" "$(card 8 Verify 3 "$W")" "$(card 4 Queued 3 "$W")"; : >"$T/log"; unset ROUTE_MAX_OPEN_PRS; r
chk "C2f unset, 5 PRs in review -> new card starts, no cap" '[[ $LOG == *"start claude2 4"* && $OUT != *"wait for my review"* ]]'
sql "delete from routes where card=4"; : >"$T/log"; ROUTE_MAX_OPEN_PRS=0 r
chk "C2g cap 0 = unlimited" '[[ $LOG == *"start claude2 4"* && $OUT != *"wait for my review"* ]]'

reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3 crash, no PR -> note + Queued, fail 1" '[[ $LOG == *"note 5 claude2 ended without a PR (failure 1"* && $LOG == *"move 5 Queued"* && $LOG != *unlabel* ]]'
# #1301: the note states the cause: rc, minutes, out size, last line
chk "C3c no out file -> cause says rc ?, out none, empty" '[[ $LOG == *"rc ?, "*" min, out none, last message: empty; fresh PR lookup 3x: none);"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
mkdir -p "$T/out"; printf '%s' '{"result":"line one\nI gave up @bob http://x.io/a"}' >"$T/out/5.out"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3d out file -> cause has size and cleaned last line" '[[ $LOG == *"out 51 bytes, last message: I gave up bob [link removed]; fresh PR lookup 3x: none);"* ]]'
rm -f "$T/out/5.out"
# #917: release (line off) must come BEFORE the move to Queued, else
# a sync-now in between pulls the card back to Now (a flap)
chk "C3x release 5 before move 5 Queued (#917)" '[[ $LOG == *"release 5 claude2"*"move 5 Queued"* ]]'
chk "C3r ended route -> leftovers reaped, one log line (#809)" '[[ $LOG == *"reap claude2 5 45"* && $OUT == *"#5 claude2: route ended, leftovers: reaped 2"* ]]'
# #331: a worker that self-merged (#286) before it ended succeeded
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
M=$(date -u -d '+1 min' +%FT%TZ)
echo '[{"number":12,"state":"MERGED","url":"u12","merged":"'"$M"'"}]' >"$T/prs/5"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3s self-merged PR -> note, row free, no failure" '[[ $OUT == *"u12 merged -> worker free"* && $LOG == *"note 5 claude2 merged its PR u12"* && $LOG != *"move 5"* && $LOG != *"without a PR"* ]] && [ -z "$(rows)" ] && [ -z "$(sql "select n from fails")" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
echo '[{"number":11,"state":"MERGED","url":"u11","merged":"2020-01-01T00:00:00Z"}]' >"$T/prs/5"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3o PR merged before the route -> still a failure" '[[ $LOG == *"ended without a PR (failure 1"* && $LOG == *"move 5 Queued"* ]]'
# #1495: a card whose PR is merged is held; the note says how to free it
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"number":11,"state":"MERGED","url":"u11","merged":"2020-01-01T00:00:00Z"}]' >"$T/prs/5"
: >"$T/log"; r
chk "C3m merged PR before start -> verify, not unlabel (#2019)" '[[ $LOG == *"act verify-merged 5 u11"* && $LOG != *"act unlabel 5"* && $LOG != *"start claude2 5"* ]]'
: >"$T/log"; reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"number":11,"state":"MERGED","url":"u11","merged":"2020-01-01T00:00:00Z"}]' >"$T/prs/5"; touch "$T/actfail-verify-merged"; r; rm -f "$T/actfail-verify-merged"
chk "C3v verify fails -> old path: unlabel, note says route-act relabel N" '[[ $LOG == *"act unlabel 5"* && $LOG == *"not started: PR u11 for this card is merged."*"route-act relabel N"* ]]'
rm -f "$T/prs/5"
# #1817: a merged partial PR is recorded and the next run starts
done5() { python3 -I -c 'import sqlite3,sys
print(*[r[0] for r in sqlite3.connect(sys.argv[1]).execute("select pr from done where card=5")])' "$T/routes.db"; }
for t in "#5 a (part of #5)" "#5 a (PR 1 of 2)"; do
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"number":11,"state":"MERGED","url":"u11","title":"'"$t"'","merged":"2020-01-01T00:00:00Z"}]' >"$T/prs/5"
: >"$T/log"; r
chk "C3p partial '$t' -> next run, no unlabel" '[[ $OUT == *"PR u11 merged (partial) -> next run"* && $LOG == *"start claude2 5"* && $LOG != *"act unlabel 5"* ]] && [ "$(done5)" = u11 ]'
done
for t in "#5 a (PR 2 of 2)" "#5 plain"; do
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"number":11,"state":"MERGED","url":"u11","title":"'"$t"'","merged":"2020-01-01T00:00:00Z"}]' >"$T/prs/5"
: >"$T/log"; r
chk "C3f full '$t' -> verified (#333, #2019)" '[[ $LOG == *"act verify-merged 5 u11"* && $OUT != *"(partial)"* && $LOG != *"start claude2 5"* ]]'
done
# #314: a refused note must not crash routing
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")" "$(card 6 Queued 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; touch "$T/actfail-note"; r
chk "C3n refused note -> warning, next card routed" '[ $RC = 0 ] && [[ $OUT == *"note refused"* && $LOG == *"move 5 Queued"* && $LOG == *"start claude2 6"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")" "$(card 6 Queued 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; touch "$T/actfail-move"; r
chk "C3m refused move -> still raises" '[ $RC != 0 ] && [[ $OUT == *"RuntimeError"* && $LOG != *"start claude2 6"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3b crash: not re-routed in the same run" '[[ $LOG != *start* ]] && [ -z "$(rows)" ]'
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r --dry-run
chk "C3c dry-run on a crash: no action, row kept" '[[ $OUT == *"would note 5"* ]] && [ -z "$LOG" ] && [ "$(rows)" = "5:claude2:running" ]'
r
chk "C4 2nd failure -> label removed" '[[ $LOG == *"act unlabel 5"* ]]'

for c in "5 Now 3 $MGR" "5 Now 3 $W CLOSED"; do
  reset; cards "$(card 5 Queued 3 "$W")"; r
  read -r n s p l st <<<"$c"; cards "$(card "$n" "$s" "$p" "$l" "$st")"; : >"$T/log"; r
  chk "C5 card '$c' -> worker stopped, row freed" '[[ $LOG == *"stop claude2 5 45 777"* && $LOG == *"act release 5 claude2"* ]] && [ -z "$(rows)" ]'
done

# #1046: manager took a routed card: an ERROR line; a closed card: none
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$MGR")"; : >"$T/log"; r
chk "C6 #1046 routed card taken by the manager: ERROR line" '[[ $OUT == *"ERROR #5 claude2: route held a card the manager took"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W" CLOSED)"; : >"$T/log"; r
chk "C7 #1046 closed card: no ERROR line" '[[ $OUT != *ERROR* ]]'

# D: Now line and "moved out of Now" (review findings 1, 2)
reset; cards "$(card 5 Queued 3 "$W")"; r; : >"$T/log"
cards "$(card 5 Now 3 "$W")"; r
chk "D1 running route: status line refreshed" '[[ $LOG == *"act status 5 claude2"* ]] && [ "$(rows)" = "5:claude2:running" ]'
# #357: the Agent field names the worker of a running card
reset; cards "$(card 5 Queued 3 "$W")"; r
chk "D1c route one card -> act now 5 claude2 (Agent) (#357)" '[[ $LOG == *"act now 5 claude2"* ]]'
cards "$(card 5 Now 3 "$W")"; : >"$T/log"; r
chk "D1d running card, empty Agent -> act agent (#357)" '[[ $LOG == *"act agent 5 claude2"* ]] && [ "$(rows)" = "5:claude2:running" ]'
agent5() { cards "$(card 5 Now 3 "$W" | sed "s/}\$/,\"agent\":\"$1\"}/")"; }
agent5 Claude2; : >"$T/log"; r
chk "D1e Agent already the worker -> no call (#357)" '[[ $LOG == *"act status 5"* && $LOG != *"act agent"* ]]'
agent5 claude3; : >"$T/log"; r
chk "D1f Agent another Claude -> set to the worker (#357)" '[[ $LOG == *"act agent 5 claude2"* ]]'
cards "$(card 5 Now 3 "$W")"; touch "$T/actfail-agent"; : >"$T/log"; r
chk "D1g Agent call fails -> warning, tick goes on (#357)" '[ $RC = 0 ] && [[ $OUT == *"WARNING: #5 Agent not set"* ]] && [ "$(rows)" = "5:claude2:running" ]'
rm -f "$T/actfail-agent"
cards "$(card 5 Queued 3 "$W")"; : >"$T/log"; r; r; r
chk "D2 young route (<10 min) never stopped for Now" '[[ $LOG != *stop* ]] && [ "$(rows)" = "5:claude2:running" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; age; : >"$T/log"; r
chk "D3 old route, 1st run not in Now -> kept" '[[ $LOG != *stop* ]] && [ "$(rows)" = "5:claude2:running" ]'
cards "$(card 5 Now 3 "$W")"; r; cards "$(card 5 Queued 3 "$W")"; r
chk "D4 back in Now resets the count" '[[ $LOG != *stop* ]]'
r
chk "D5 2nd run in a row not in Now -> stopped" '[[ $LOG == *"stop claude2 5 45 777"* ]] && [ -z "$(rows)" ]'
# #4762: a fix run (open PR) moved out of Now by the one-Now rule
reset; cards "$(card 5 Queued 3 "$W")"; r; age; sql "update routes set pr='u/9'"; r; : >"$T/log"; r
chk "D6 fix run not in Now -> kept, put back in Now (#4762)" '[[ $LOG != *stop* && $LOG == *"act now 5 claude2"* ]] && [ "$(rows)" = "5:claude2:running" ]'

# E: pid reuse, DECISION (review findings 3, 7)
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
mkproc 45 999; : >"$T/log"; r
chk "E1 same pid, new start time -> worker gone" '[[ $OUT == *"ended with no PR"* && $LOG != *"stop "* && $LOG != *"status 5"* ]]'
# #2062: PR opened after the tick's PR snapshot -> found at run end
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
mkproc 45 999; touch "$T/prs-stale-5"
echo '[{"url":"u/9","state":"OPEN"}]' >"$T/prs/5"; : >"$T/log"; r
chk "E1b PR newer than the cache -> review, not a failure (#2062)" '[[ $OUT != *"ended with no PR"* && $OUT == *"PR u/9 -> review"* ]]'
rm -f "$T/prs-stale-5" "$T/prs/5"
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
L=$(printf 'x%.0s' $(seq 600))
printf '{"result":"DECISION: ask @%s at https://evil.example/x or www.e.example? <!-- ask: y --> %s"}' bob "$L" >"$T/out/5.out"
: >"$T/log"; r
chk "E2 DECISION -> flag for me, no user ask, unlabel, Queued, freed" '[[ $LOG != *"act ask"* && $LOG == *"act unlabel 5"* && $LOG == *"act move 5 Queued"* && $LOG == *"act release 5"* ]] && [ -z "$(rows)" ] && [ "$(wc -l <"$T/state/flags.jsonl")" = 1 ]'
FL=$(cat "$T/state/flags.jsonl")
chk "E3 flag text: no @, links or markers" '[[ $FL != *"@"* && $FL != *"evil"* && $FL != *"www."* && $FL != *"<!--"* && $FL == *"ask bob"* && $FL == *"\"worker\": \"claude2\""* ]]'
chk "E4 flag text capped at 500 chars" '[ "$(python3 -c "import json;print(len(json.loads(open(\"$T/state/flags.jsonl\").read())[\"text\"]))")" -le 500 ]'
chk "E4b whole text stored in full (#352), still no @ or links" '[ "$(python3 -c "import json;print(len(json.loads(open(\"$T/state/flags.jsonl\").read())[\"full\"]))")" -gt 600 ] && [[ $FL != *"evil"* ]]'
chk "E5 DECISION not counted as a failure" '[ $? = 0 ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
echo '{"result":"Done. DECISION: none"}' >"$T/out/5.out"; : >"$T/log"; r
chk "E6 other last message -> failure path" '[[ $LOG == *"failure 1"* && ! -e $T/state/flags.jsonl ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
echo '{"result":"FLAG: tests need root"}' >"$T/out/5.out"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
chk "E7 FLAG with an open PR -> flag wins, no review row" '[[ $OUT == *"FLAG for the manager"* && $LOG == *"act unlabel 5"* ]] && [ -z "$(rows)" ] && grep -q "tests need root" "$T/state/flags.jsonl"'
# #2017: DONE ALREADY goes through the claim gate
done_run() { reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
  printf '{"result":"%s"}' "$1" >"$T/out/5.out"; : >"$T/log"; r; }
done_run 'DONE ALREADY: merged in #12. Evidence: tools/route-act:1'
chk "E8a DONE ALREADY, gate passes (row has no refusal, #2076) -> note, verify once, no unlabel" '[[ $LOG == *"gate route-done: DONE ALREADY"* && $LOG == *"act note 5 claude2: "* && $LOG == *"act verify 5"* && $LOG != *"act unlabel"* && $LOG != *"act move"* && $LOG == *"act release 5"* ]] && [ "$(grep -c "act verify" <<<"$LOG")" = 1 ] && [ -z "$(rows)" ]'
touch "$T/gate-refuse"; done_run 'DONE ALREADY: merged in #12.'
chk "E8b DONE ALREADY, gate refuses (refusal saved in row, #2076) -> label kept (unlabel), no verify, refusal in note" '[[ $LOG == *"act unlabel 5"* && $LOG != *"act verify"* && $LOG == *"claim gate refused: refused by the evidence gate"* && $LOG == *"act note 5"* ]] && grep -q "\"kind\": \"done\"" "$T/state/flags.jsonl" && tail -1 "$T/state/flags.jsonl" | grep -q "refused by the evidence gate"'
done_run 'FLAG: needs a decision'
chk "E8c plain FLAG does not call the gate or verify" '[[ $LOG != *"gate route-done"* && $LOG != *"act verify"* && $LOG == *"act unlabel 5"* && $LOG == *"act move 5 Queued"* ]]'
rm -f "$T/gate-refuse"
cards "$(card 5 Queued 3 "$MGR")"; rm -f "$T/prs/5"; : >"$T/log"; r
chk "E8 flagged (manager-labelled) card not re-dispatched" '[[ $LOG != *"start"* ]]'
python3 -I -c 'import json
for i in range(205): print(json.dumps({"card": i}))' >"$T/state/flags.jsonl"
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
echo '{"result":"FLAG: x"}' >"$T/out/5.out"; r
chk "E9 flag file keeps the last 200" '[ "$(wc -l <"$T/state/flags.jsonl")" = 200 ] && tail -1 "$T/state/flags.jsonl" | grep -q "FLAG: x"'

# #1326: a transient flag is retried once, after 30 min
FR=$T/state/flag-retry.json
flagged() { # TEXT: card 5 ends with a flag
  reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
  printf '{"result":"%s"}' "$1" >"$T/out/5.out"; r; }
oldflag() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
for v in d.values(): v["at"]-=1900
json.dump(d,open(sys.argv[1],"w"))' "$FR"; }
flagged "FLAG: gh returned HTTP 503 twice"
chk "E10 transient flag -> recorded, still flagged" '[[ $LOG == *"act unlabel 5"* ]] && grep -q "\"5\"" "$FR" && [[ $LOG != *relabel* ]]'
: >"$T/log"; r
chk "E11 under 30 min -> no relabel" '[[ $LOG != *relabel* ]]'
r --dry-run; oldflag; : >"$T/log"; r --dry-run
chk "E12 dry run: says it would, changes nothing" '[[ $OUT == *"would relabel 5"* && $LOG != *relabel* ]] && grep -q "false" "$FR"'
: >"$T/log"; r
chk "E13 after 30 min -> relabel + one note" '[[ $LOG == *"act relabel 5"* && $LOG == *"act note 5 retrying once after a transient flag (FLAG: gh returned"* ]]'
: >"$T/log"; r
chk "E14 retried once only" '[[ $LOG != *relabel* ]]'
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
printf '{"result":"FLAG: gh returned HTTP 503 twice"}' >"$T/out/5.out"; r; oldflag; : >"$T/log"; r
chk "E15 2nd transient flag -> not retried" '[[ $LOG != *relabel* ]]'
flagged "FLAG: needs a decision on the schema"
chk "E16 non-transient flag -> untouched" '[ ! -e "$FR" ] && [[ $LOG == *"act unlabel 5"* && $LOG != *relabel* ]]'
flagged "FLAG USER: rate limit of my own account"
chk "E17 user flag -> never retried" '[ ! -e "$FR" ]'

# F: stop-all, sweep (review findings 4, 8), old db
reset; cards "$(card 5 Queued 3 "$W")"; r; : >"$T/log"; r --stop-all
chk "F1 --stop-all: stop, release, no rows" '[[ $LOG == *"stop claude2 5 45 777"* && $LOG == *"act release 5 claude2"* ]] && [ -z "$(rows)" ]'
# #326: save the work before the kill, journal it, never block the stop
reset; cards "$(card 5 Queued 3 "$W")"; r; : >"$T/log"; r --stop-all
chk "F2 --stop-all saves before it stops (#326)" '[[ $LOG == *"save claude2 5"*"stop claude2 5 45 777"* ]]'
chk "F3 result is a line in claude-work.log" 'grep -q "stop-all: #5 claude2 stopped; work: saved: pushed 1" "$T/state/claude-work.log"'
reset; cards "$(card 5 Queued 3 "$W")"; r; : >"$T/log"; : >"$T/save-fails"; r --stop-all
chk "F4 save fails: worker still stopped, freed, rc 0" '[ $RC = 0 ] && [[ $LOG == *"stop claude2 5 45 777"* ]] && [ -z "$(rows)" ] && grep -q "NOT SAVED" "$T/state/claude-work.log"'
reset; cards "$(card 5 Queued 3 "$W")"; r; rm -rf "$T/proc"/*; : >"$T/log"; r --stop-all
chk "F5 worker already gone: nothing to save" '[[ $LOG != *"save "* ]] && grep -q "work: not running" "$T/state/claude-work.log"'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
mkproc 70 5 70 bash /x/as-claude2 route-7 bash -lc y
mkproc 71 5 70 bash /x/as-claude2 route-8 bash -lc y
mkproc 72 5 72 bash /x/other route-9
: >"$T/log"; r
chk "F2 sweep stops a route leader with no row" '[[ $LOG == *"stop claude2 7 70 5"* ]]'
chk "F3 sweep spares rows, non-leaders, others" '[[ $LOG != *"stop claude2 5 "* && $LOG != *" 8 71"* && $LOG != *" 9 72"* ]]'
# 3 workers (#262): each orphan stopped as its own worker
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
mkproc 73 5 73 bash /x/as-worker claude3 route-11 bash -lc y
mkproc 74 5 74 bash /x/as-worker claude4 route-12 bash -lc y
mkproc 75 5 75 bash /x/as-worker claude1 route-13
: >"$T/log"; r
chk "F5 sweep: claude3/claude4 orphans by worker" '[[ $LOG == *"stop claude3 11 73 5"* && $LOG == *"stop claude4 12 74 5"* && $LOG != *" 13 75"* ]]'
reset; python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("create table routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT)")
c.execute("insert into routes values(5,\"claude2\",1,45,\"review\",\"u\")"); c.commit()' "$T/routes.db"
echo '[{"number":12,"state":"OPEN","url":"u12"}]' >"$T/prs/5"
cards "$(card 5 Verify 3 "$W")"; r
chk "F4 old routes.db (no st/miss) still works" '[ $RC = 0 ] && [ "$(rows)" = "5:claude2:review" ]'

# SO: #330 STOP-ONE (Stop on one Claude's row)
reset; cards "$(card 21 Queued 3 "$W")" "$(card 22 Queued 3 "$W")"
mkdir -p "$T/state/STOP-ONE"; : >"$T/state/STOP-ONE/claude2"
ROUTE_WORKERS="claude2 claude3" r
chk "SO1 stopped worker gets no card, the other does" '[[ $LOG != *"start claude2"* && $LOG == *"start claude3 21"* ]] && [ "$(rows)" = "21:claude3:running" ]'
chk "SO1b stopped worker: state stopped in the log" '[[ $OUT == *"claude2: stopped (STOP-ONE)"* ]]'
rm -rf "$T/state/STOP-ONE"
reset; cards "$(card 21 Queued 3 "$W")" "$(card 22 Queued 3 "$W")"
ROUTE_WORKERS="claude2 claude3" r
: >"$T/log"; ROUTE_WORKERS="claude2 claude3" r --stop-one claude3
chk "SO2 --stop-one stops that worker only, row freed" '[[ $LOG == *"stop claude3 22"* && $LOG != *"stop claude2"* ]] && [ "$(rows)" = "21:claude2:running" ]'
r --stop-one 'a;b'
chk "SO3 bad worker name -> usage, exit 2" '[ $RC = 2 ]'
reset; cards "$(card 21 Queued 3 "$W")"; ROUTE_WORKERS="claude2 claude3" r
mkdir -p "$T/state/STOP-ONE"; : >"$T/state/STOP-ONE/claude2"; : >"$T/log"
ROUTE_WORKERS="claude2 claude3" r --stop-one claude3
chk "SO4 --stop-one runs while another worker is stopped; keeps its run" '[ $RC = 0 ] && [[ $LOG != *stop* ]] && [ "$(rows)" = "21:claude2:running" ]'
rm -rf "$T/state/STOP-ONE"

fi; stamp main

write_final_start
# #2187: what part2 exports for every later part, so each runs alone
export ROUTE_PRS_BACKOFF=0.01 ROUTE_PRS_CACHE_TTL=0 ROUTE_PRS_CACHE_DIR=$T/prs-cache
# Sections 2..6 live in lib/route-parts (#1048, shellcheck memory).
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want part2; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part2.sh"; fi; stamp part2
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want part3; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part3.sh"; fi; stamp part3
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want part4; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part4.sh"; fi; stamp part4
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want part5; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part5.sh"; fi; stamp part5
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want part6; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part6.sh"; fi; stamp part6
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want timeout; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part-timeout.sh"; fi; stamp timeout
# shellcheck source=/dev/null  # CI runs shellcheck without -x
if want endrace; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part-ended-pr-race.sh"; fi; stamp endrace
if want blocker; then tm=$SECONDS; . "$(dirname "$0")/lib/route-parts/part-blocker-prio.sh"; fi; stamp blocker
case " $RAN " in *" ${ROUTE_TEST_ONLY:-$RAN} "*) ;; *) echo "FAIL  unknown ROUTE_TEST_ONLY=$ROUTE_TEST_ONLY"; F=$((F+1));; esac
echo "parts run: ${RAN# }"
echo "---"; echo "passed $P, failed $F"
[ "$F" = 0 ]
