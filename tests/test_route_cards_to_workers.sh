#!/bin/bash
# Offline tests for tools/route-cards-to-workers (#239). Board,
# PRs, worker start/stop and /proc are fakes in a temp dir.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $2"; F=$((F+1)); }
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
# "kill": the wake timeout kills the router mid-review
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
# #445: no real unblock tool (it would call gh); a stub per test
cat >"$T/bin/unblock" <<'XEOF'
#!/bin/bash
echo "unblock $*" >>"$RT/unblock.log"
cat "$RT/unblock-out" 2>/dev/null; exit 0
XEOF
chmod +x "$T/bin/unblock"; export ROUTE_UNBLOCK_CMD=$T/bin/unblock
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export REVIEW_DIR=$T/rev ROUTE_ACT_CMD=$T/bin/act ROUTE_LIMITS=$T/limits.csv
export ROUTE_MAX_5H=80  # default is off (#612); test the gate itself
export ROUTE_EXAM_AUTO=off  # #756: only the EX tests sit exams
export ROUTE_P0_SPLIT=off  # #556: the split tests turn it on
export ROUTE_P0_GRACE_S=0  # #555: no wait; the G tests set it
export ROUTE_WORKERS=claude2 ROUTE_OUT=$T/out PATH=$T/bin:$PATH
export STATE_DIR=$T/state; mkdir -p "$T/state"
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
mkdir -p "$T/out"
# host load/memory (#373): healthy fakes, so the real host never matters
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
host() { printf 'MemTotal: 2000000 kB\nMemAvailable: %s kB\n' "$1" >"$T/meminfo"
  echo "$2 1.00 1.00 1/200 999" >"$T/loadavg"; }
host 1000000 0.50

reset() { rm -f "$T/unblock.log" "$STATE_DIR/P0" "$STATE_DIR/P0-stale" "$T"/actfail-* "$T"/prsfail-* "$T/state/flags.jsonl" "$T/routes.db" "$T/log" "$T/start-fails" "$T/save-fails" "$T/state/claude-work.log" "$T"/fail-* "$T/review.rc" "$T/review.verdict" "$T"/hint-* "$T"/files-*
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

# A: assignment
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")" "$(card 7 Queued 0 "$MGR")"
r
chk "A1 idle worker gets top card (prio); manager card skipped (#830)" '[[ $OUT == *"claude2: gets #6"* ]] && [[ $LOG == *"start claude2 6"* ]]'
chk "A2 manager-labelled card never routed" '[[ $LOG != *" 7"* ]]'
chk "A3 card to Now (status line), no routine note (#267)" '[[ $LOG == *"act now 6 claude2"* && $LOG != *"act note 6"* && $LOG != *"move 6 Now"* ]]'
chk "A4 row written running" '[ "$(rows)" = "6:claude2:running" ]'
cards "$(card 5 Queued 3 "$W")" "$(card 6 Now 1 "$W")"; r
chk "A5 busy worker gets nothing more" '[ "$(grep -c "^start" "$T/log")" = 1 ]'

reset; cards "$(card 5 Queued 3 "$W")"; r --dry-run
chk "A6 dry-run: prints, starts nothing, no row" '[[ $OUT == *"gets #5"* ]] && [ -z "$LOG" ] && [ -z "$(rows)" ]'

reset; cards "$(card 5 Now 3 "$W")" "$(card 8 Queued 3 "$W" CLOSED)"; r
chk "A7 only Queued+open cards" '[[ $OUT == *"no worker-ok card"* ]] && [ -z "$LOG" ]'

reset; cards "$(card 5 Queued 3 "$W")"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "A8 limits high -> no start" '[[ $OUT == *"limits high"* ]] && [ -z "$LOG" ]'
chk "A8b limits beat lists the Queued worker-ok card (#614)" 'grep -q "\"queued_ok\": \[5\]" "$T/state/router-heartbeat.json"'
echo "$(( $(date +%s) - 7200 )),85,10,0" >"$T/limits.csv"; r
chk "A9 stale limit row ignored" '[[ $LOG == *"start claude2 5"* ]]'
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
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $*" >>"$RT/log"
[ -e "$RT/start-fails" ] && exit 1
if [ "$2" = --split ]; then  # #556: split run, own key
  [ -e "$RT/split-start-fails" ] && exit 1
  mkproc "7$3" 888 "7$3" bash /x/as-worker "$1" "route-split-$3"; echo "7$3 888"; exit 0; fi
[ -e "$RT/fail-$2" ] && exit 2
mkproc "4$2" 777 "4$2" bash /x/as-claude2 "route-$2"; echo "4$2 777"
EOF

# C: life cycle of a route
reset; cards "$(card 5 Queued 3 "$W")" "$(card 9 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 3 "$W")"
rm -rf "$T/proc/45"; echo '[{"number":12,"state":"OPEN","url":"u12"}]' >"$T/prs/5"; : >"$T/log"; r
# #275: a PR waiting for my review does not keep the worker idle
chk "C1 done + PR -> review, same run takes next card" '[ "$(rows)" = "5:claude2:review 9:claude2:running" ] && [[ $LOG == *"start claude2 9"* ]]'
echo '[{"number":12,"state":"CLOSED","url":"u12"}]' >"$T/prs/5"
cards "$(card 5 Verify 3 "$W")" "$(card 9 Now 3 "$W")"; : >"$T/log"; r
chk "C2 PR closed -> review row freed, run kept" '[ "$(rows)" = "9:claude2:running" ] && [[ $LOG != *"start"* ]]'
# #275: cap on PRs waiting for my review (ROUTE_MAX_OPEN_PRS)
reset; cards "$(card 9 Queued 3 "$W")"; r; : >"$T/log"
sql "update routes set state='review'"
for n in 6 7 9; do echo '[{"number":1'$n',"state":"OPEN","url":"u1'$n'"}]' >"$T/prs/$n"; done
for n in 6 7; do sql "insert into routes (card,worker,state,started) select $n,worker,'review',started from routes where card=9"; done
cards "$(card 6 Verify 3 "$W")" "$(card 7 Verify 3 "$W")" "$(card 9 Verify 3 "$W")" "$(card 4 Queued 3 "$W")"; r
chk "C2b 3 PRs in review -> no new card" '[[ $OUT == *"3 PRs wait for my review"* ]] && [[ $LOG != *start* ]]'
chk "C2d heartbeat says cap (#275 alarm)" 'grep -q '"'"'"state": "cap"'"'"' "$T/state/router-heartbeat.json"'
cards "$(card 6 Verify 3 "$W")" "$(card 7 Verify 3 "$W")" "$(card 9 Verify 3 "$W")" "$(card 4 Queued 3 "$W")"; ROUTE_MAX_OPEN_PRS=4 r
chk "C2c cap 4 -> new card starts" '[[ $LOG == *"start claude2 4"* ]]'

reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3 crash, no PR -> note + Queued, fail 1" '[[ $LOG == *"note 5 claude2 ended without a PR (failure 1"* && $LOG == *"move 5 Queued"* && $LOG != *unlabel* ]]'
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

# E: pid reuse, DECISION (review findings 3, 7)
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
mkproc 45 999; : >"$T/log"; r
chk "E1 same pid, new start time -> worker gone" '[[ $OUT == *"ended with no PR"* && $LOG != *"stop "* && $LOG != *"status 5"* ]]'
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
cards "$(card 5 Queued 3 "$MGR")"; rm -f "$T/prs/5"; : >"$T/log"; r
chk "E8 flagged (manager-labelled) card not re-dispatched" '[[ $LOG != *"start"* ]]'
python3 -I -c 'import json
for i in range(205): print(json.dumps({"card": i}))' >"$T/state/flags.jsonl"
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
echo '{"result":"FLAG: x"}' >"$T/out/5.out"; r
chk "E9 flag file keeps the last 200" '[ "$(wc -l <"$T/state/flags.jsonl")" = 200 ] && tail -1 "$T/state/flags.jsonl" | grep -q "FLAG: x"'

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

# SA: #250 STOP-ALL
reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/state/STOP-ALL"; r
chk "SA12 STOP-ALL: no routing, no start" '[ $RC = 0 ] && [[ $OUT == *"STOP-ALL set; not routing"* ]] && [[ $LOG != *start* ]]'
rm -f "$T/state/STOP-ALL"; reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/stop-mid"; r; rm -f "$T/stop-mid"
chk "SA18 switch set mid-run: worker not started" '[ $RC = 0 ] && [[ $OUT == *"STOP-ALL set, not starting"* ]] && [[ $LOG != *start* ]]'
r --stop-all
chk "SA13 --stop-all runs even with STOP-ALL set" '[ $RC = 0 ]'
rm -f "$T/state/STOP-ALL"
reset; cards "$(card 5 Queued 3 "$W")"
python3 -I -c 'import fcntl,sys,time
f=open(sys.argv[1],"w");fcntl.flock(f,fcntl.LOCK_EX);open(sys.argv[2],"w").close();time.sleep(4)' "$T/routes.db.lock" "$T/locked" &
HP=$!; for _ in $(seq 50); do [ -e "$T/locked" ] && break; sleep 0.1; done
ROUTE_LOCK_WAIT=10 r --stop-all
chk "SA14 --stop-all waits for a held lock, then runs" '[ $RC = 0 ] && [[ $OUT != *"another route run"* ]]'
wait $HP; rm -f "$T/locked"
python3 -I -c 'import fcntl,sys,time
f=open(sys.argv[1],"w");fcntl.flock(f,fcntl.LOCK_EX);open(sys.argv[2],"w").close();time.sleep(4)' "$T/routes.db.lock" "$T/locked" &
HP=$!; for _ in $(seq 50); do [ -e "$T/locked" ] && break; sleep 0.1; done
ROUTE_LOCK_WAIT=1 r --stop-all
chk "SA15 --stop-all lock timeout -> exit 1" '[ $RC = 1 ] && [[ $OUT == *"another route run"* ]]'
r
chk "SA16 normal run with lock held: quiet exit 0" '[ $RC = 0 ]'
wait $HP; rm -f "$T/locked"

# G: fix runs on a red or conflicting worker PR (plan step 3a)
pr5() { # STATE HEAD FIX
  printf '[{"number":12,"state":"%s","url":"u12","head":"%s","fix":"%s"}]' \
    "$1" "$2" "$3" >"$T/prs/5"; }
fx() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s"%r for r in c.execute("select n,noted,head from fixes")))' "$T/routes.db"; }
review() { # FIX [HEAD]: route card 5 into review on PR u12
  reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
  rm -rf "$T/proc/45"; pr5 OPEN "${2:-h1}" "$1"; r; : >"$T/log"; }
ended() { rm -rf "$T/proc/45"; r; : >"$T/log"; } # fix run ends, PR open
review "ci: build"
chk "G0 setup: route in review" '[ "$(rows)" = "5:claude2:review" ]'
r
chk "G1 red PR -> fix run started with --fix URL" '[[ $LOG == *"start claude2 5 --fix u12"* ]] && [ "$(rows)" = "5:claude2:running" ]'
chk "G2 fix run: card to Now + status line" '[[ $LOG == *"act now 5 claude2"* && $LOG == *"act status 5 claude2"* ]]'
chk "G3 fix counted (n=1, head h1)" '[ "$(fx)" = "1:0:h1" ]'
ended
chk "G4 fix run ends, PR open -> back to review" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *failure* ]]'
r
chk "G5 same head < 10 min -> wait, no start" '[[ $OUT == *"same head; waiting"* ]] && [[ $LOG != *start* ]]'
sql "update fixes set last=last-700"; r
chk "G6 same head after 10 min -> fix run 2" '[[ $LOG == *"start claude2 5 --fix u12"* ]] && [ "$(fx)" = "2:0:h1" ]'
ended; pr5 OPEN h2 "ci: @bob https://evil.example/x <!-- ask: y --> www.e.example"; r
chk "G7 cap: no 3rd run, one note" '[[ $LOG != *start* && $LOG == *"act note 5 claude2"*"after 2 fix runs"* ]] && [ "$(fx)" = "2:1:h1" ]'
chk "G8 note sanitized (no @, links, markers)" '[[ $LOG != *"@"* && $LOG != *evil* && $LOG != *"www."* && $LOG != *"<!--"* ]]'
: >"$T/log"; r
chk "G9 cap note not repeated" '[[ $LOG != *note* && $LOG != *start* ]]'

review "ci: build"; r; ended; pr5 OPEN h2 "ci: build"; r
chk "G10 new head -> fix run at once (no gap)" '[[ $LOG == *"start claude2 5 --fix u12"* ]] && [ "$(fx)" = "2:0:h2" ]'

review "conflict"; r
chk "G11 conflict -> fix run" '[[ $LOG == *"--fix u12"* ]]'
review "conflict"; sql "update routes set started=1, miss=3"; r
python3 -I -c 'import sqlite3,sys,time
c=sqlite3.connect(sys.argv[1]); s,m=c.execute("select started,miss from routes").fetchone()
sys.exit(0 if s>time.time()-60 and m==0 else 1)' "$T/routes.db"
chk "G12 fix start resets started and miss" '[ $? = 0 ]'

review ""; r
chk "G13 no fix (green/pending/UNKNOWN) -> wait, no start" '[[ $LOG != *start* ]] && [ "$(rows)" = "5:claude2:review" ] && [ -z "$(fx)" ]'
review "ci: build"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "G14 limits high -> no fix run" '[[ $OUT == *"not now (limits"* && $LOG != *start* ]] && [ -z "$(fx)" ]'
review "ci: build"; : >"$T/stop-mid"; r; rm -f "$T/stop-mid" "$T/state/STOP-ALL"
chk "G15 STOP-ALL mid-run -> no fix run" '[[ $LOG != *start* ]] && [ -z "$(fx)" ]'
review "ci: build"; r --dry-run
chk "G16 dry-run -> would start, nothing done" '[[ $OUT == *"would start a fix run"* ]] && [ -z "$LOG" ] && [ -z "$(fx)" ] && [ "$(rows)" = "5:claude2:review" ]'
review "ci: build"; touch "$T/start-fails"; r; rm -f "$T/start-fails"
chk "G17 fix start fails -> row stays review, round used" '[[ $OUT == *"fix start failed"* ]] && [ "$(rows)" = "5:claude2:review" ] && [ "$(fx)" = "1:0:h1" ]'
review "ci: build"; r; pr5 CLOSED h1 ""; ended
chk "G18 fix run ends, PR closed -> free, no failure" '[[ $OUT == *"fix run ended, PR closed"* ]] && [ -z "$(rows)" ] && [[ $LOG != *failure* && $LOG != *"move 5 Queued"* ]]'
review "ci: build"; r; rm -rf "$T/proc/45"; pr5 CLOSED h1 ""
echo '{"result":"DECISION: rewrite the test?"}' >"$T/out/5.out"; : >"$T/log"; r
chk "G19 DECISION from a fix run -> flag + free" '[[ $LOG == *"act unlabel 5"* && $LOG != *"act ask"* ]] && [ -z "$(rows)" ]'

review ""; printf '[{"number":11,"state":"OPEN","url":"u11","head":"x","fix":"ci: a"},{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":""}]' >"$T/prs/5"; r
chk "G20 only the route's own PR counts" '[[ $LOG != *start* ]] && [ -z "$(fx)" ]'
# #275: a fix run waits while the worker runs another card
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 3 "$W")"
sql "update routes set state='running' where card=5"; rm -rf "$T/proc/45"
pr5 OPEN h1 ""; r; pr5 OPEN h1 "ci: build"; : >"$T/log"; r
chk "G21 worker busy -> fix waits, no 2nd process" '[[ $OUT == *"worker busy"* ]] && [[ $LOG != *"--fix"* ]] && [[ $(rows) == *"9:claude2:running"* ]]'
# the busy card ends in the same tick and a new card waits: the
# deferred fix goes first, else new cards starve it (846 skips)
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 3 "$W")" "$(card 7 Queued 3 "$W")"
printf '[{"number":19,"state":"OPEN","url":"u19","head":"g","fix":""}]' >"$T/prs/9"
rm -rf "$T/proc/49"; : >"$T/log"; r
chk "G22 worker frees in same tick -> fix before new card" '[[ $LOG == *"start claude2 5 --fix u12"* && $LOG != *"start claude2 7"* ]]'

# V: shadow auto-review of a green worker PR (plan step 3b-0)
# called only inside chk strings (eval): SC2317, SC2329 (newer shellcheck)
# shellcheck disable=SC2317,SC2329
rv() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s:%s"%r for r in c.execute("select pr,head,rc,verdict from reviews order by at")))' "$T/routes.db"; }
rvage() { sql "update reviews set at=at-3700"; }
rvnow() { sql "update reviews set at=strftime('%s','now')"; }
review ""; r
chk "V1 green PR -> one review, row kept" '[[ $LOG == "review 12"* ]] && [ "$(rv)" = "u12:h1:0:changes" ] && [ "$(rows)" = "5:claude2:review" ]'
: >"$T/log"; r
chk "V2 same head: no second review" '[[ $LOG != *review* ]]'
rvage; r
chk "V2 same head after 1 h: still none" '[[ $LOG != *review* ]]'
rvage5() { sql "update reviews set at=at-600"; }
rvnow; pr5 OPEN h2 ""; r
chk "V3 head after a changes verdict: waits 5 min" '[[ $LOG != *review* ]] && [[ $OUT == *"5 min after a fix push"* ]]'
rvage5; r
chk "V3 ... after a changes verdict, 10 min: reviewed (#506)" '[[ $LOG == *"review 12"* ]] && [[ $(rv) == *"u12:h2:0:changes"* ]]'
# a plain re-push (earlier verdict not "changes", no fix run) keeps the 1 h gap
# #798: checks pending -> held; red -> fix run, no review; green -> reviewed
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","pending":true}]' >"$T/prs/5"; r
r  # first tick adopts the PR into a review row; second tick may review
chk "V22 pending checks: no review, says so" '[[ $LOG != *review* ]] && [ -z "$(rv)" ] && [[ $OUT == *"checks pending"* ]]'
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"ci: lint","pending":false}]' >"$T/prs/5"; r
chk "V23 red checks: no review (fix run owns it)" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"
printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","pending":false}]' >"$T/prs/5"; r; r
chk "V24 green: reviewed" '[[ $LOG == *"review 12"* ]] && [ -n "$(rv)" ]'
review ""; echo no-blocking-findings >"$T/review.verdict"; r; : >"$T/log"
rvnow; pr5 OPEN h2 ""; rvage5; r
chk "V3b plain re-push after 10 min: still waits 1 h" '[[ $LOG != *review* ]] && [[ $OUT == *"1 per card per hour"* ]]'
rvage; r
chk "V3b plain re-push after 1 h: reviewed" '[[ $LOG == *"review 12"* ]] && [[ $(rv) == *"u12:h2:0:"* ]]'
# a fix run on the old head, then a new head: short gap, even if the verdict was not "changes"
review ""; echo no-blocking-findings >"$T/review.verdict"; r; : >"$T/log"
sql "insert into fixes(pr,card,n,noted,last,head) values('u12',5,1,0,0,'h1')"
rvnow; pr5 OPEN h2 ""; rvage5; r
chk "V3c fix run then new head, 10 min: reviewed" '[[ $LOG == *"review 12"* ]]'
review ""; echo 2 >"$T/review.rc"; r; : >"$T/log"
chk "V4 rc 2: kept as a retry" '[ "$(rv)" = "u12:h1:2:" ]'
rm -f "$T/review.rc"; rvage; r
chk "V4 rc 2 retried after 1 h" '[[ $LOG == *"review 12"* ]] && [ "$(rv)" = "u12:h1:0:changes" ]'
review ""; echo 3 >"$T/review.rc"; r; : >"$T/log"; rvage5; r
chk "V5 rc 3 (bad output): retried once after 5 min (#588)" '[[ $LOG == *"review 12"* ]] && [ "$(rv)" = "u12:h1:3:" ]'
: >"$T/log"; rvage; r
chk "V5 rc 3 twice: final, not retried, says so" '[[ $LOG != *review* ]] && [[ $OUT == *"gave up after 2 runs"* ]] && [ "$(rv)" = "u12:h1:3:" ]'
review ""; echo 3 >"$T/review.rc"; r; : >"$T/log"; r
chk "V5 rc 3 retry waits 5 min" '[[ $LOG != *review* ]]'
rm -f "$T/review.rc"; rvage5; r
chk "V5 rc 3 then ok: verdict kept (#588 PR 369 case)" '[ "$(rv)" = "u12:h1:0:changes" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; pr5 OPEN h1 ""; echo "$(date +%s),95,10" >"$T/limits.csv"; : >"$T/log"; r
chk "V6 limits high: no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
: >"$T/limits.csv"; : >"$T/state/STOP-ALL"; r; rm -f "$T/state/STOP-ALL"
chk "V7 STOP-ALL: no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
ROUTE_REVIEW=off r
chk "V8 ROUTE_REVIEW=off: no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'
r --dry-run
chk "V9 dry run: would, no call" '[[ $OUT == *"would auto-review PR 12"* ]] && [[ $LOG != *review* ]] && [ -z "$(rv)" ]'
r
chk "V10 post: only the post, no other act" '[[ $LOG == "reap claude2 5 45"$'"'"'\n'"'"'"review 12"$'"'"'\n'"'"'"act reviewpost 12 $T/rev/pr-12-h1.md" ]] && [ "$(rows)" = "5:claude2:review" ]'
review ""; : >"$T/review.kill"; r; rm -f "$T/review.kill"
chk "V12 router killed mid-review: rc 2 row" '[ "$(rv)" = "u12:h1:2:" ]'
: >"$T/log"; r
chk "V12 next tick: no new review" '[[ $LOG != *review* ]]'

# V21 (#635): same head, PR body edited -> a new review of head+body
prb() { printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1","fix":"","bodytag":"%s"}]' "$1" >"$T/prs/5"; }
review ""; prb aaaaaaaa; r; : >"$T/log"; rvage; r
chk "V21 same head, same body: no new review" '[[ $LOG != *review* ]] && [ "$(rv)" = "u12:h1-aaaaaaaa:0:changes" ]'
prb bbbbbbbb; rvage5; r
chk "V21 same head, body edited: new review, own row (5 min gap)" '[[ $LOG == *"review 12"* ]] && [ "$(rv)" = "u12:h1-aaaaaaaa:0:changes u12:h1-bbbbbbbb:0:changes" ]'
chk "V21 ... its post names the head+body file" '[[ $LOG == *"reviewpost 12 $T/rev/pr-12-h1-bbbbbbbb.md"* ]]'

# V13-V19 (#432, step 3b-1): "changes" is posted once per (pr, head)
pa() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s" % (r[0], "posted" if r[1] else "none") for r in c.execute("select head,posted_at from reviews order by at")))' "$T/routes.db"; }
review ""; r
chk "V13 changes -> posted, posted_at set" '[[ $LOG == *"act reviewpost 12 $T/rev/pr-12-h1.md"* ]] && [ "$(pa)" = "h1:posted" ]'
: >"$T/log"; rvage; r
chk "V14 same head again: not posted twice" '[[ $LOG != *reviewpost* && $LOG != *review* ]]'
rvnow; pr5 OPEN h2 ""; rvage; r
chk "V14 new head: its own post" '[[ $LOG == *"reviewpost 12 $T/rev/pr-12-h2.md"* ]] && [ "$(pa)" = "h1:posted h2:posted" ]'
for v in no-blocking-findings needs-main-review; do
  review ""; echo $v >"$T/review.verdict"; r
  chk "V15 $v: never posted" '[[ $LOG == "review 12" ]] && [ "$(pa)" = "h1:none" ]'
done
review ""; : >"$T/actfail-reviewpost"; r
chk "V16 post fails: not marked, review kept" '[ "$(pa)" = "h1:none" ] && [ "$(rv)" = "u12:h1:0:changes" ]'
rm -f "$T/actfail-reviewpost"; : >"$T/log"; r
chk "V16 post retried next tick, no new review" '[[ $LOG == "act reviewpost 12 "* ]] && [ "$(pa)" = "h1:posted" ]'
review ""; : >"$T/actfail-reviewpost"; r; rm -f "$T/actfail-reviewpost"; : >"$T/log"
ROUTE_REVIEW=off r
chk "V17 kill switch: failed post is not retried" '[[ $LOG != *reviewpost* ]] && [ "$(pa)" = "h1:none" ]'
review ""; echo 3 >"$T/review.rc"; r
chk "V18 refused review (rc 3): nothing posted" '[[ $LOG != *reviewpost* ]]'
review ""; echo 2 >"$T/review.rc"; r
chk "V18 retry review (rc 2): nothing posted" '[[ $LOG != *reviewpost* ]]'
review ""; r --dry-run
chk "V19 dry run: nothing posted" '[[ $LOG != *reviewpost* ]]'
# an old DB without posted_at is upgraded in place
review ""; sql "alter table reviews drop column posted_at"; r
chk "V20 old table without posted_at is upgraded" '[ "$(pa)" = "h1:none" ] || [ "$(pa)" = "h1:posted" ]'
review "ci: build"
chk "V11 red PR: fix run, no review" '[[ $LOG != *review* ]] && [ -z "$(rv)" ]'

# P: tools/route-prs (fake gh, fake config)
RP=${RP:-"$D/tools/route-prs"}
cat >"$T/bin/gh" <<'EOF2'
#!/bin/bash
if [ "$1 $2" = "pr view" ]; then echo "$*" >"$RT/view-args"
  [ -e "$RT/view.json" ] && cat "$RT/view.json"; exit; fi
if [ "$1" = api ]; then echo "$*" >"$RT/api-args"; echo apiuser; exit; fi
echo "$*" >>"$RT/gh-args"; echo "${GH_CALLER:-none}" >>"$RT/gh-caller"
# #353: each line of gh-fails is one bad reply, used up in order
if [ -s "$RT/gh-fails" ]; then m=$(head -1 "$RT/gh-fails"); sed -i 1d "$RT/gh-fails"
  case $m in empty) exit 0;; cut) echo '[{"number":'; exit 0;;
  *) echo "HTTP 504: 504 Gateway Timeout" >&2; exit 1;; esac; fi
if [ -e "$RT/gh.json" ]; then cat "$RT/gh.json"; exit; fi
echo '[{"number":1,"state":"OPEN","url":"u1","headRefName":"claude2/185-x"},
{"number":2,"state":"MERGED","url":"u2","headRefName":"claude2/18-y","headRefOid":"h2","mergedAt":"2026-12-14T09:00:00Z"},
{"number":3,"state":"OPEN","url":"u3","headRefName":"claude3/18-z"}]'
EOF2
chmod +x "$T/bin/gh"; echo "PUBLIC_REPO=OWNER/PUB" >"$T/board.env"
export ROUTE_PRS_BACKOFF=0.01 ROUTE_PRS_CACHE_TTL=0 ROUTE_PRS_CACHE_DIR=$T/prs-cache
p() { rm -f "$T/gh-args"; OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" "$@" 2>&1); RC=$?; }
# #830: route-act unlabel hands the card back: manager label added
cat >"$T/bin/gh-act" <<'XEOF'
#!/usr/bin/env bash
echo "$*" >>"$T_GHACT"
XEOF
chmod +x "$T/bin/gh-act"; : >"$T/gh-act.log"
echo "REPO=OWNER/BOARD" >"$T/act.env"
OUT=$(T_GHACT=$T/gh-act.log GH=$T/bin/gh-act BOARD_CONFIG=$T/act.env tools/route-act unlabel 5 2>&1); RC=$?
chk "P0a unlabel: removes worker-ok and adds manager (#830)" '[ $RC = 0 ] && grep -q "issue edit 5 .*--remove-label worker-ok --add-label manager" "$T/gh-act.log"'
p claude2 18
chk "P1 only WORKER/CARD- branches, mergedAt passed (#331)" '[ "$OUT" = "[{\"number\": 2, \"state\": \"MERGED\", \"url\": \"u2\", \"head\": \"h2\", \"fix\": \"\", \"pending\": false, \"changes\": false, \"ask\": \"\", \"ask_at\": 0, \"merged\": \"2026-12-14T09:00:00Z\", \"reddit\": [], \"bodytag\": \"e3b0c442\"}]" ]'
chk "P2 public repo, all states" '[[ $(cat "$T/gh-args") == *"-R OWNER/PUB --state all"* ]]'
# #353: checks of all 100 PRs in one query -> GitHub 504
chk "P2b all-PR list: no checks, no mergeable" '[[ $(head -1 "$T/gh-args") == *headRefOid*mergedAt* && $(head -1 "$T/gh-args") != *statusCheckRollup* && $(head -1 "$T/gh-args") != *mergeable* ]]'
chk "P2c no open PR of mine -> one gh call" '[ "$(wc -l <"$T/gh-args")" = 1 ]'
p 'a;b' 1
chk "P3 bad worker name -> exit 2" '[ $RC = 2 ]'
: >"$T/board.env"; p claude2 18
chk "P4 no PUBLIC_REPO -> exit 2" '[ $RC = 2 ] && [[ $OUT == *"no PUBLIC_REPO"* ]]'
echo "PUBLIC_REPO=OWNER/PUB" >"$T/board.env"
# #567: Reddit-query lines of the PR body -> "reddit" (worker text, as is)
printf '[{"number":4,"state":"OPEN","url":"u4","headRefName":"claude2/18-q","headRefOid":"h4","mergeable":"MERGEABLE","statusCheckRollup":[],"body":"x\\nReddit-query: a b\\n  reddit-query: r/sub: c\\nReddit-query:\\nno Reddit-query: mid"}]' >"$T/gh.json"
p claude2 18; OUT=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["reddit"])' <<<"$OUT")
chk "P9r body lines -> reddit list (own line only)" '[ "$OUT" = "['"'a b', 'r/sub: c'"']" ]'
rm -f "$T/gh.json"
gj() { # MERGEABLE ROLLUP-JSON [STATE]: one PR, print its fix
  printf '[{"number":9,"state":"%s","url":"u9","headRefName":"claude2/18-a","headRefOid":"h9","mergeable":"%s","statusCheckRollup":%s}]' \
    "${3:-OPEN}" "$1" "$2" >"$T/gh.json"
  p claude2 18; OUT=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["fix"])' <<<"$OUT"); }
CR() { printf '{"__typename":"CheckRun","name":"%s","status":"%s","conclusion":"%s"}' "$@"; }
SC() { printf '{"__typename":"StatusContext","context":"%s","state":"%s"}' "$@"; }
gj MERGEABLE "[]"
chk "P5 open PR -> 2nd call: open PRs, mergeable, rollup" '[ "$(wc -l <"$T/gh-args")" = 2 ] && [[ $(tail -1 "$T/gh-args") == *"--state open"*mergeable,statusCheckRollup* ]]'
gj MERGEABLE "[$(CR lint COMPLETED FAILURE),$(CR test COMPLETED SUCCESS),$(CR build COMPLETED TIMED_OUT)]"
chk "P6 red CheckRuns -> ci: sorted names" '[ "$OUT" = "ci: build, lint" ]'
gj MERGEABLE "[$(SC ext ERROR)]"
chk "P7 StatusContext ERROR -> ci" '[ "$OUT" = "ci: ext" ]'
gj CONFLICTING "[$(CR lint COMPLETED FAILURE)]"
chk "P8 conflict wins over red" '[ "$OUT" = "conflict" ]'
gj MERGEABLE "[$(CR lint COMPLETED FAILURE),$(CR test IN_PROGRESS "")]"
chk "P9 red + pending CheckRun -> wait" '[ -z "$OUT" ]'
gj MERGEABLE "[$(CR lint COMPLETED FAILURE),$(SC ext PENDING)]"
chk "P10 red + pending StatusContext -> wait" '[ -z "$OUT" ]'
gj UNKNOWN "[]"
chk "P11 UNKNOWN, no checks -> no fix" '[ -z "$OUT" ]'
gj MERGEABLE "[$(CR a COMPLETED SUCCESS),$(CR b COMPLETED SKIPPED),$(CR c COMPLETED NEUTRAL)]"
chk "P12 green/skipped/neutral -> no fix" '[ -z "$OUT" ]'
gj CONFLICTING "[]" CLOSED
chk "P13 closed PR -> no fix" '[ -z "$OUT" ]'
gj MERGEABLE '[{"name":"old","status":"COMPLETED","conclusion":"FAILURE"}]'
chk "P14 CheckRun without __typename -> ci" '[ "$OUT" = "ci: old" ]'
# #312: pending = a check still runs (Stop hook counts only done PRs)
gp() { gj "$@"; OUT=$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["pending"])' <<<"$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" claude2 18)"); }
gp MERGEABLE "[$(CR a COMPLETED SUCCESS),$(CR b IN_PROGRESS "")]"
chk "P16 running CheckRun -> pending" '[ "$OUT" = True ]'
gp MERGEABLE "[$(SC ext EXPECTED)]"
chk "P17 expected StatusContext -> pending" '[ "$OUT" = True ]'
gp MERGEABLE "[$(CR a COMPLETED SUCCESS),$(SC ext SUCCESS)]"
chk "P18 all done -> not pending" '[ "$OUT" = False ]'
gp MERGEABLE "[$(CR b IN_PROGRESS "")]" CLOSED
chk "P19 closed PR -> not pending" '[ "$OUT" = False ]'
# >128 KiB of gh output (one argv string max, man 2 execve)
python3 -I -c '
import json
c = [{"__typename": "CheckRun", "name": "n" * 60,
      "status": "COMPLETED", "conclusion": "SUCCESS"}] * 40
x = [{"number": i, "state": "MERGED", "url": "u", "mergeable":
      "UNKNOWN", "headRefName": "claude2/%d-x" % i,
      "headRefOid": "h", "statusCheckRollup": c}
     for i in range(100)]
print(json.dumps(x))' >"$T/gh.json"
p claude2 18
chk "P15 gh output >128 KiB -> still parsed" \
  '[ $RC = 0 ] && [ $(wc -c <"$T/gh.json") -gt 131072 ] && [[ $OUT == "[{\"number\": 18,"* ]]'
# #340/#344 changes: an owner comment or review newer than the head
# commit with the marker line or a fallback prefix; never "Fixed".
# Fake PR JSON both ways.
gv() { # COMMIT-DATE [STATE] [FIELD]: one PR + view.json, print FIELD
  printf '[{"number":9,"state":"%s","url":"u9","headRefName":"claude2/18-a","headRefOid":"h9"}]' "${2:-OPEN}" >"$T/gh.json"
  python3 -I -c 'import json,sys; print(json.dumps({"commits": [{"committedDate": "2026-01-01T00:00:00Z"}, {"committedDate": sys.argv[1]}], "comments": json.loads(sys.argv[2]), "reviews": json.loads(sys.argv[3])}))' "$1" "${CM:-[]}" "${RV:-[]}" >"$T/view.json"
  rm -f "$T/view-args" "$T/api-args"
  OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env ROUTE_OWNER=${OWN-me} "$RP" claude2 18 | python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0][sys.argv[1]])' "${3:-changes}"); }
cm() { # DATE BODY [AUTHOR]
  python3 -I -c 'import json,sys; print(json.dumps({"createdAt": sys.argv[1], "body": sys.argv[2], "author": {"login": sys.argv[3]}}))' "$1" "$2" "${3:-me}"; }
MK='<!-- manager: changes -->'
CM="[$(cm 2026-12-14T05:33:24Z "$MK
Rename X to Y.")]" gv 2026-12-14T05:32:19Z
chk "P20 marker line, newer than head -> changes" '[ "$OUT" = True ]'
# #547: ask_at = epoch of that review (the router compares it to the last fix run)
CM="[$(cm 2026-12-14T05:33:24Z "$MK
Rename X to Y.")]" gv 2026-12-14T05:32:19Z OPEN ask_at
chk "P20b ask_at is the review time as epoch (#547)" '[ "$OUT" = 1797226404 ]'
chk "P21 view asks PR 9 on the public repo" '[ "$(cat "$T/view-args")" = "pr view 9 -R OWNER/PUB --json comments,reviews,commits" ]'
CM="[$(cm 2026-12-14T05:33:24Z "$MK
Rename X to Y.")]" gv 2026-12-14T05:40:00Z
chk "P22 worker pushed after it -> no changes" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Fixed: changed X")]" gv 2026-12-14T05:40:00Z
chk "P23 worker reply 'Fixed: changed X' -> no changes (#344 bug)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Fixed: quoted the request:
$MK")]" gv 2026-12-14T05:40:00Z
chk "P23b body starting Fixed never counts, even with marker" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "One CHANGE needed")]" gv 2026-12-14T05:40:00Z
chk "P23c plain 'change' word -> no changes" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Reviewed by the manager: approved")]" gv 2026-12-14T05:40:00Z
chk "P24 newer approval comment -> no changes" '[ "$OUT" = False ]'
RV='[{"submittedAt":"2026-12-14T06:00:00Z","body":"Manager review: rename it","author":{"login":"me"}}]' gv 2026-12-14T05:40:00Z
chk "P25 bare 'Manager review' (review) -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "Manager review: good, merge it")]" gv 2026-12-14T05:40:00Z
chk "P25j approval 'Manager review: good' -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "[claude] Review: changes - add a test")]" gv 2026-12-14T05:40:00Z
chk "P25b fallback '[claude] Review: changes' -> changes" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] Review: changes - add X")]" gv 2026-12-14T05:40:00Z
chk "P25k '[L4 claude] Review: changes' -> changes (#566)" '[ "$OUT" = True ]'
# #348: my comments get a "[claude] " prefix; #566: the bare
# "Manager review" prefix no longer counts with or without it
CM="[$(cm 2026-12-14T06:00:00Z "[claude] Manager review: good")]" gv 2026-12-14T05:40:00Z
chk "P25h '[claude] Manager review' -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] Manager review: good")]" gv 2026-12-14T05:40:00Z
chk "P25i '[L4 claude] Manager review' -> no changes (#566)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "[claude] Manager review (auto)
$MK

[auto-review] changes (PR 9, head h9)")]" gv 2026-12-14T05:40:00Z
chk "P25l route-act auto review (marker line) -> changes (#566)" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] $MK
Rename X.")]" gv 2026-12-14T05:40:00Z
chk "P25m speaker tag before marker line -> changes (#746)" '[ "$OUT" = True ]'
CM="[$(cm 2026-12-14T06:00:00Z "[L4 claude] $MK
Rename X.")]" gv 2026-12-14T05:40:00Z OPEN ask_at
chk "P25n speaker tag before marker line -> ask_at set (#746)" '[ "$OUT" != 0 ]'
CM="[$(cm 2026-12-14T06:00:00Z "see [a] [b] $MK")]" gv 2026-12-14T05:40:00Z
chk "P25o two tags or text before marker -> no changes (#746)" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK" stranger)]" gv 2026-12-14T05:40:00Z
chk "P25c marker from another login -> no changes" '[ "$OUT" = False ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK
old ask"),$(cm 2026-12-14T07:00:00Z "[claude] Review: changes - new ask"),$(cm 2026-12-14T08:00:00Z "Fixed: done")]" gv 2026-12-14T05:40:00Z OPEN ask
chk "P25d ask = newest request, not the Fixed reply" '[ "$OUT" = "[claude] Review: changes - new ask" ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK")]" gv 2026-12-14T05:40:00Z OPEN ask
chk "P25e marker-only request -> ask is the body" '[ "$OUT" = "$MK" ]'
CM="[$(cm 2026-12-14T06:00:00Z "Fixed: x")]" gv 2026-12-14T05:40:00Z OPEN ask
chk "P25f no request -> ask empty" '[ -z "$OUT" ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK" apiuser)]" OWN="" gv 2026-12-14T05:40:00Z
chk "P25g no ROUTE_OWNER -> owner from gh api user" '[ "$OUT" = True ] && [ -e "$T/api-args" ]'
CM="[$(cm 2026-12-14T06:00:00Z "$MK")]" gv 2026-12-14T05:40:00Z CLOSED
chk "P26 closed PR -> no changes, no view call" '[ "$OUT" = False ] && [ ! -e "$T/view-args" ]'
# #879: the approve-pr file pr-N-HEAD12.ok for the head clears the ask; a comment never does
gh9() { printf '[{"number":9,"state":"OPEN","url":"u9","headRefName":"claude2/18-a","headRefOid":"abcdef1234567890"}]' >"$T/gh.json"; python3 -I -c 'import json,sys; print(json.dumps({"commits": [{"committedDate": sys.argv[1]}], "comments": json.loads(sys.argv[2]), "reviews": []}))' 2026-12-14T05:40:00Z "$CM" >"$T/view.json"
  OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env ROUTE_OWNER=me REVIEW_DIR=$T/rev "$RP" claude2 18 | python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["changes"])'); }
ASK=$(cm 2026-12-14T06:00:00Z "$MK
fix")
rm -rf "${T:?}/rev"; mkdir -p "$T/rev"; : >"$T/rev/pr-9-abcdef123456.ok"
CM="[$ASK]" gh9
chk "P28 .ok for the head -> no changes (#879)" '[ "$OUT" = False ]'
rm -f "$T/rev/"*; : >"$T/rev/pr-9-1234567890ab.ok"
CM="[$ASK]" gh9
chk "P29 .ok for an older head -> still changes (#879)" '[ "$OUT" = True ]'
rm -f "$T/rev/"*
CM="[$ASK,$(cm 2026-12-14T06:10:00Z "Manager: OK on abcdef1"),$(cm 2026-12-14T06:11:00Z "[L4 claude] Manager: OK (head abcdef1)")]" gh9
chk "P29b OK comments but no .ok -> still changes (#879)" '[ "$OUT" = True ]'
gv 2026-12-14T05:40:00Z; echo "not json" >"$T/view.json"; GH=$T/bin/gh BOARD_CONFIG=$T/board.env ROUTE_OWNER=me "$RP" claude2 18 >"$T/o" 2>&1; rc=$?
chk "P27 bad view output -> changes false, still exit 0" '[ $rc = 0 ] && [ -e "$T/view-args" ] && grep -q "changes.: false" "$T/o"'
rm -f "$T/view.json"
# #353: retry with backoff when gh gives a bad reply
gf() { printf '%s\n' "$@" >"$T/gh-fails"; }
gj MERGEABLE "[$(CR lint COMPLETED FAILURE)]"; gf empty; p claude2 18
chk "R1 empty reply once -> retried, right result" '[ $RC = 0 ] && [[ $OUT == *"try 1/3: bad JSON"* && $OUT == *\"fix\":\ \"ci:\ lint\"* ]] && [ "$(wc -l <"$T/gh-args")" = 3 ]'
gf cut; p claude2 18
chk "R2 cut-off JSON once -> retried, exit 0, says why" '[ $RC = 0 ] && [[ $OUT == *"try 1/3: bad JSON"* ]] && [[ $OUT == *\"fix\"* ]]'
gf 504 504 504; p claude2 18
chk "R3 3 bad replies -> exit 1, 3 tries, no JSON" '[ $RC = 1 ] && [[ $OUT == *"try 3/3: HTTP 504"* ]] && [ "$(wc -l <"$T/gh-args")" = 3 ] && [[ $OUT != *\"fix\"* ]]'
printf '%s\n' x 504 >"$T/gh-fails"; sed -i 1d "$T/gh-fails"; p claude2 18
chk "R4 2nd call (open PRs) retried too" '[ $RC = 0 ] && [ "$(wc -l <"$T/gh-args")" = 3 ] && [[ $(tail -1 "$T/gh-args") == *"--state open"* ]]'
gf 504 504; s=$(date +%s%N); ROUTE_PRS_BACKOFF=0.5 p claude2 18; s=$(( ($(date +%s%N)-s)/1000000 ))
chk "R5 backoff grows: 0.5s + 1s waits" '[ $RC = 0 ] && [ "$s" -ge 1500 ]'
rm -f "$T/gh.json" "$T/gh-fails"
# #836: GH_CALLER names the tool; pr list replies are cached
rm -f "$T/gh-caller"; p claude2 18
chk "T1 gh runs with GH_CALLER=route-prs" '[ "$(sort -u "$T/gh-caller")" = route-prs ]'
export ROUTE_PRS_CACHE_TTL=60
rm -rf "$T/prs-cache"; p claude3 18; c=$(wc -l <"$T/gh-args")
rm -f "$T/gh-args"; p claude2 18; p claude3 18; p claude2 18
chk "T2 warm cache: 3 more lookups -> no gh call" '[ "$c" = 2 ] && [ ! -e "$T/gh-args" ]'
chk "T2b every worker still gets its own PRs" 'p claude2 18; [[ $OUT == *u2* && $OUT != *u3* ]] && p claude3 18 && [[ $OUT == *u3* && $OUT != *u2* ]]'
touch -d "2 minutes ago" "$T"/prs-cache/*.json; p claude2 18
chk "T3 older than the TTL -> asked again" '[ "$(wc -l <"$T/gh-args")" = 1 ]'
rm -rf "$T/prs-cache"; gf 504 504 504; p claude2 18; rm -f "$T/gh-fails"; p claude2 18
chk "T4 a failed lookup is not cached" '[ $RC = 0 ] && [ "$(wc -l <"$T/gh-args")" = 1 ]'
cf=("$T"/prs-cache/*.json); printf 'junk' >"${cf[0]}"; p claude2 18
chk "T5 a damaged cache file -> asked again" '[ $RC = 0 ] && [ "$(wc -l <"$T/gh-args")" = 1 ]'
export ROUTE_PRS_CACHE_TTL=0
rm -f "$T/gh.json" "$T/gh-fails"

# #275: 3 workers, 3 worker-ok cards -> one distinct card each,
# top priority first; a 4th card waits (no double booking)
reset; cards "$(card 21 Queued 1 "$W")" "$(card 22 Queued 2 "$W")" "$(card 23 Queued 3 "$W")" "$(card 24 Queued 4 "$W")"
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "M1 3 workers each get one card" '[[ $LOG == *"start claude2 21"* && $LOG == *"start claude3 22"* && $LOG == *"start claude4 23"* && $LOG != *" 24"* ]]'
chk "M2 3 rows running" '[ "$(rows)" = "21:claude2:running 22:claude3:running 23:claude4:running" ]'
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "M3 second run: all busy, nothing new" '[ "$(grep -c "^start" "$T/log")" = 3 ]'

# D: a card with an open PR but no row (row lost) is adopted
reset; cards "$(card 31 Queued 1 "$W")" "$(card 32 Queued 2 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/31"
r
chk "D1 open PR adopted as review, no 2nd run" '[[ $LOG != *"start claude2 31"* && $OUT == *"has open PR u/pull/9"* ]]'
chk "D2 worker takes the next card" '[[ $LOG == *"start claude2 32"* ]]'
chk "D3 rows: 31 review, 32 running" '[ "$(rows)" = "31:claude2:review 32:claude2:running" ]'
echo '[{"state":"CLOSED","url":"u/pull/8","fix":""}]' >"$T/prs/32"
reset; cards "$(card 33 Queued 1 "$W")"
echo '[{"state":"CLOSED","url":"u/pull/8","fix":""}]' >"$T/prs/33"; r
chk "D4 closed PR only -> normal start" '[[ $LOG == *"start claude2 33"* ]]'
# H: heartbeat for tools/worker-alarm (#275)
HB=$T/state/router-heartbeat.json
hb() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); v=d["workers"]["claude2"]
print(v["state"], ",".join(map(str, v.get("cards", []))))' "$HB"; }
reset; rm -f "$HB"; cards "$(card 5 Now 3 "$W")"; r
chk "H1 no worker-ok card -> no-cards" '[ "$(hb)" = "no-cards " ]'
reset; cards "$(card 5 Queued 3 "$W")"; r
chk "H2 started -> busy" '[ "$(hb)" = "busy " ]'
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")"; touch "$T/start-fails"; r
chk "H3 all starts fail -> start-fails + cards" '[ "$(hb)" = "start-fails 6,5" ]'
reset; cards "$(card 5 Queued 3 "$W")"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "H4 limits high -> limits" '[ "$(hb)" = "limits " ]'
reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/state/STOP-ALL"; r; rm -f "$T/state/STOP-ALL"
chk "H5 STOP-ALL -> stop-all" '[ "$(hb)" = "stop-all " ]'
reset; rm -f "$HB"; cards "$(card 5 Queued 3 "$W")"; r --dry-run
chk "H6 dry-run writes no heartbeat" '[ ! -e "$HB" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/31"; r
chk "H7 only an adopted PR -> no-cards, not start-fails" '[ "$(hb)" = "no-cards " ]'
# #445: the idle line says why queued cards do not start
reset; cards "$(card 5 Queued 1 "$MGR")" "$(card 6 Queued 2 "$MGR")"; r
chk "W1 queued but manager-held: line names them" '[[ $OUT == *"claude2: idle, no worker-ok card in Queued (Queued: #5 #6 manager)"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")" "$(card 7 Queued 2 "$MGR")"
ROUTE_WORKERS="claude5" r
chk "W2 hinted card: 'held back', manager one 'manager'" '[[ $OUT == *"(Queued: #7 manager; #5 held back"* ]]'
reset; cards "$(card 5 Now 1 "$W")"; r
chk "W3 nothing queued: no suffix" '[[ $OUT == *"no worker-ok card in Queued"* && $OUT != *"(Queued:"* ]]'
# #445: blocked cards do not start; unblock-cards output lifts the label
BL='"worker-ok","blocked"'
reset; cards "$(card 5 Queued 1 "$BL")"; r
chk "W4 blocked card is not started; line names it" '[[ $LOG != *"start claude2 5"* && $OUT == *"(Queued: #5 blocked)"* ]]'
reset; echo "#5: unblocked (#3 done)" >"$T/unblock-out"; cards "$(card 5 Queued 1 "$BL")"; r
chk "W5 unblock step ran and the card starts in the same tick" '[ -s "$T/unblock.log" ] && [[ $LOG == *"start claude2 5"* ]]'
rm -f "$T/unblock-out"
reset; cards "$(card 5 Queued 1 "$BL")"; r --dry-run
chk "W6 dry-run passes --dry-run to unblock" 'grep -q -- "unblock --dry-run" "$T/unblock.log"'
reset; ROUTE_UNBLOCK=off r
chk "W7 ROUTE_UNBLOCK=off skips the step" '[ ! -s "$T/unblock.log" ]'
# #312: heartbeat "review" = PRs waiting for the manager
rv() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
print(" ".join("%s:%s:%s" % (x["card"], x["pr"], x["since"] > 0) for x in d["review"]))' "$HB"; }
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":""}]' >"$T/prs/31"; r; r
chk "H8 green PR in review -> listed" '[ "$(rv)" = "31:u/pull/9:True" ]'
s1=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["review"][0]["since"])' "$HB")
sql "update waits set since=since-600"; r
s2=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["review"][0]["since"])' "$HB")
chk "H9 since kept across runs" '[ "$s2" = $((s1 - 600)) ]'
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"","pending":true}]' >"$T/prs/31"; r
chk "H10 CI pending -> not listed" '[ -z "$(rv)" ]'
cards "$(card 31 "Waiting on user" 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":""}]' >"$T/prs/31"; r
chk "H11 card Waiting on user -> not listed" '[ -z "$(rv)" ]'
cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"ci: lint"}]' >"$T/prs/31"; r
chk "H12 red PR -> fix run, not listed" '[ -z "$(rv)" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":""}]' >"$T/prs/31"; r; r
echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "H13 limits high -> still listed" '[ "$(rv)" = "31:u/pull/9:True" ]'
# #650: heartbeat "routes" = the routes table; user = last auto-review needs-main-review
rt() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
print(" ".join("%s:%s:%s:%s" % (x["card"], x["worker"], x["state"], x["user"]) for x in d["routes"]))' "$HB"; }
chk "H13b review row listed in routes, user false" '[ "$(rt)" = "31:claude2:review:False" ]'
sql "insert into reviews(pr,head,card,at,rc,verdict) values('u/pull/9','h1',31,1,0,'needs-main-review')"; r
chk "H13c needs-main-review verdict -> user true (#650)" '[ "$(rt)" = "31:claude2:review:True" ]'
# #312: red PR whose fix runs are used up still needs the manager
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"ci: lint"}]' >"$T/prs/31"; r
sql "insert or replace into fixes(pr,card,n,noted,last,head) values('u/pull/9',31,2,1,0,'h1')"; r
chk "H14 red PR, fix runs used up -> listed" '[ "$(rv)" = "31:u/pull/9:True" ]'
# #344: manager asked for a change after the head commit -> the
# worker's turn: a fix run (same budget), not listed, no review
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"","changes":true}]' >"$T/prs/31"; r; r
chk "H15 change asked -> fix run, not listed, no review" '[[ $LOG == *"start claude2 31 --fix u/pull/9"* ]] && [ -z "$(rv)" ] && [[ $LOG != *review* ]] && [ "$(rows)" = "31:claude2:running" ]'
echo '[{"state":"OPEN","url":"u/pull/9","head":"h2","fix":"","changes":false}]' >"$T/prs/31"
rm -rf "$T/proc/431"; r; r
chk "H16 worker pushed after it -> listed again" '[ "$(rv)" = "31:u/pull/9:True" ]'
echo '[{"state":"OPEN","url":"u/pull/9","head":"h2","fix":"","changes":true}]' >"$T/prs/31"
sql "update fixes set n=2,head='h2'"; : >"$T/log"; r
chk "H17 change asked, budget used -> note, listed, no start" '[[ $LOG != *start* && $LOG == *"after 2 fix runs: change asked"* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
# #374: budget used, worker pushed h2 after the last run, manager
# then asks on h2 -> ONE extra run; never a second extra
sql "update fixes set head='h1',noted=1"; : >"$T/log"; r
chk "H17b new ask on new head, budget used -> extra run" '[[ $LOG == *"start claude2 31 --fix u/pull/9"* && $OUT == *"extra"* ]] && [ "$(fx)" = "3:0:h2" ]'
rm -rf "$T/proc/431"; r; : >"$T/log"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h3","fix":"","changes":true}]' >"$T/prs/31"; r
chk "H17c extra used -> no second extra, note, listed" '[[ $LOG != *start* && $LOG == *"after 3 fix runs"* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h1","fix":"ci: lint"}]' >"$T/prs/31"; r
sql "insert or replace into fixes(pr,card,n,noted,last,head) values('u/pull/9',31,2,1,0,'h0')"; : >"$T/log"; r
chk "H17d red PR, budget used, new head -> no extra" '[[ $LOG != *start* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
reset; cards "$(card 31 Queued 1 "$W")"
echo '[{"state":"OPEN","url":"u/pull/9","head":"h2","fix":"","changes":false}]' >"$T/prs/31"; r; rm -rf "$T/proc/431"; r; : >"$T/log"; r
chk "H18 no change asked, green -> no fix run" '[[ $LOG != *start* ]] && [ "$(rv)" = "31:u/pull/9:True" ]'
# 2026-12-14: a GitHub 504 in one PR lookup killed the whole tick
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"; touch "$T/prsfail-5"; : >"$T/log"; r
chk "L1 ended run, PR lookup fails -> rc 0, row kept" '[ $RC = 0 ] && [[ $OUT == *"PR lookup failed"* ]] && [ "$(rows)" = "5:claude2:running" ]'
rm -f "$T/prsfail-5"; echo '[{"state":"OPEN","url":"u12"}]' >"$T/prs/5"; r; touch "$T/prsfail-5"; : >"$T/log"; r
chk "L2 review row, PR lookup fails -> rc 0, row kept" '[ $RC = 0 ] && [ "$(rows)" = "5:claude2:review" ]'
reset; cards "$(card 6 Queued 1 "$W")" "$(card 7 Queued 3 "$W")"; touch "$T/prsfail-6"; r
chk "L3 start: lookup fails -> card skipped, next one starts" '[ $RC = 0 ] && [[ $OUT == *"#6: PR state unknown"* ]] && [[ $LOG != *"start claude2 6"* ]] && [[ $LOG == *"start claude2 7"* ]]'
# X (#333): endings that are not failures; skip done cards
end5() { reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
  printf '{"result":"%s"}' "$1" >"$T/out/5.out"; : >"$T/log"; r; }
end5 'FLAG USER: which domain name?'
chk "X1 FLAG USER -> unlabel, Waiting on user, no failure" '[[ $LOG == *"act unlabel 5"* && $LOG == *"act move 5 Waiting on user"* && $LOG != *"move 5 Queued"* && $LOG != *"without a PR"* ]] && [ -z "$(rows)" ] && [ -z "$(sql "select n from fails")" ]'
chk "X2 FLAG USER: flag row kind user, no direct ask" '[[ $LOG != *"act ask"* ]] && grep -q "\"kind\": \"user\".*which domain" "$T/state/flags.jsonl"'
end5 'DONE ALREADY: merged in PR 60'
chk "X3 DONE ALREADY -> note, unlabel, not moved, no failure" '[[ $LOG == *"act note 5 claude2: DONE ALREADY: merged in PR 60"* && $LOG == *"act unlabel 5"* && $LOG != *"act move"* && $LOG != *"without a PR"* ]] && [ -z "$(rows)" ] && grep -q "\"kind\": \"done\"" "$T/state/flags.jsonl"'
end5 '**FLAG:** tests need root'
chk "X4 markdown bold FLAG still a flag" '[[ $LOG == *"move 5 Queued"* && $LOG != *"without a PR"* ]] && grep -q "\"kind\": \"flag\"" "$T/state/flags.jsonl"'
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60","merged":"2026-12-13T09:00:00Z"}]' >"$T/prs/5"; r
chk "X5 merged PR -> not started, flag, note, unlabel; next card starts" '[[ $LOG != *"start claude2 5"* && $LOG == *"act unlabel 5"* && $LOG == *"act note 5 not started: PR u/pull/60"* && $LOG == *"start claude2 6"* ]] && grep -q "\"card\": 5.*\"kind\": \"done\"" "$T/state/flags.jsonl"'
rm -rf "$T/proc"/*; sql "delete from routes"; cards "$(card 5 Queued 3 "$W")"; : >"$T/log"; r
chk "X6 re-labelled, same merged PR -> starts (manager override)" '[[ $LOG == *"start claude2 5"* && $LOG != *"unlabel"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60"},{"state":"OPEN","url":"u/pull/61"}]' >"$T/prs/5"; r
chk "X7 merged + open PR -> adopted for review, no skip flag" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *unlabel* ]]'
reset; cards "$(card 5 Queued 3 "$W")"
echo '[{"state":"MERGED","url":"u/pull/60"}]' >"$T/prs/5"; r --dry-run
chk "X8 dry-run: skip printed, nothing written" '[[ $OUT == *"already merged"* && $OUT == *"would unlabel 5"* ]] && [ -z "$LOG" ] && [ ! -e "$T/state/flags.jsonl" ]'
# Y: #343 Queued P0-P2 cards without worker-ok are named; old and
# ownerless ones go into the heartbeat "untriaged" (Stop hook)
SEEN=$T/state/untriaged-seen.json
ut() { python3 -I -c 'import json,sys
print(sorted(x["card"] for x in json.load(open(sys.argv[1]))["untriaged"]))' "$HB"; }
agent() { printf '{"number":%s,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":["manager"],"agent":"claude"}' "$1"; }
reset; rm -f "$SEEN"; cards "$(card 7 Queued 1 "$MGR")" "$(card 8 Queued 2 "")" "$(card 9 Queued 3 "$MGR")"
r
chk "Y1 P1 manager card: held line; unlabelled P2 and P3 manager not named" '[[ $OUT == *"#7 P1 held: manager label"* && $OUT != *"#8 P"* && $OUT != *"#9 P"* ]]'
chk "Y2 first seen now: not yet in the heartbeat" '[ "$(ut)" = "[]" ] && [ -e "$SEEN" ]'
echo "{\"7\": $(( $(date +%s) - 700 ))}" >"$SEEN"; r
chk "Y3 seen 11+ min: in the heartbeat" '[ "$(ut)" = "[7]" ]'
cards "$(card 7 Queued 1 "")"; r
chk "Y4 manager label removed: gone from the heartbeat and the seen file" '[ "$(ut)" = "[]" ] && [[ $OUT != *"#7 P1"* ]] && [ "$(cat "$SEEN")" = "{}" ]'
echo "{\"7\": $(( $(date +%s) - 700 ))}" >"$SEEN"; cards "$(agent 7)"; r
chk "Y5 owner tag (Agent field): named in output, not in the heartbeat" '[[ $OUT == *"#7 P1 held"* ]] && [ "$(ut)" = "[]" ]'
echo "{\"7\": $(( $(date +%s) - 700 ))}" >"$SEEN"; cards "$(card 7 Queued 1 "$MGR")" "$(card 6 Waiting 1 "$MGR")" "$(card 5 Queued 1 "$MGR" CLOSED)"; r --dry-run
chk "Y6 dry-run: line printed, seen file and heartbeat untouched; other statuses ignored" '[[ $OUT == *"#7 P1 held"* && $OUT != *"#6 P"* && $OUT != *"#5 P"* ]] && grep -q "\"7\": " "$SEEN" && [ "$(ut)" = "[]" ]'
# S: #403 a worker in no-cards for STARVE_MIN min goes into "starved"
SS=$T/state/starved-seen.json
sv() { python3 -I -c 'import json,sys
print(" ".join(x["worker"] for x in json.load(open(sys.argv[1]))["starved"]))' "$HB"; }
sage() { echo "{\"claude2\": $(( $(date +%s) - $1 ))}" >"$SS"; }
reset; rm -f "$SS"; cards "$(card 5 Now 3 "$W")"; r
chk "S1 first no-cards tick: clock starts, not starved" '[ -z "$(sv)" ] && [ -e "$SS" ]'
sage 240; r
chk "S2 no-cards 4 min: not starved" '[ -z "$(sv)" ]'
sage 360; r
chk "S3 no-cards 6 min: claude2 starved" '[ "$(sv)" = claude2 ]'
sage 360; r --dry-run; cp "$SS" "$T/ss.dry"
chk "S4 dry-run: seen file untouched" 'grep -q "claude2" "$T/ss.dry" && [ "$(sv)" = claude2 ]'
sage 360; cards "$(card 5 Queued 3 "$W")"; r
chk "S5 worker busy again: cleared, clock gone" '[ -z "$(sv)" ] && [ "$(cat "$SS")" = "{}" ]'
# #953 a starved worker + nothing queued: file standing work once
cat >"$T/bin/standing" <<'XEOF'
#!/bin/bash
echo "standing $* open=$STANDING_OPEN" >>"$RT/log"; echo "filed x: Queued: #900 Job"
XEOF
chmod +x "$T/bin/standing"; export ROUTE_STANDING_CMD=$T/bin/standing
sage 360; reset; cards "$(card 5 Now 3 "$W")"; r
chk "ST1 starved, nothing queued: standing tool called once with --apply" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
sage 240; reset; cards "$(card 5 Now 3 "$W")"; r
chk "ST2 not starved yet: not called" '[[ $LOG != *standing* ]]'
sage 360; reset; cards "$(card 5 Now 3 "$W")"; r --dry-run
chk "ST3 dry run: not called" '[[ $LOG != *standing* ]]'
# #994: the gate is the starved verdict only; blocked cards and parents no longer hide it
WL=$T/state/claude-work.log
sage 360; reset; cards "$(card 5 Now 3 "$W")" "$(card 6 Queued 3 "$W,\"blocked\"")"; r
chk "ST4 a blocked worker-ok card is Queued: still called, journal says filed #900" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ] && grep -q "standing: filed #900" "$WL"'
# the 2026-12-17 board: 828 and 843 blocked, 867 a parent with an open sub-card, starved worker
sage 360; reset; cards "$(card 828 Queued 3 "$W,\"blocked\"")" "$(card 843 Queued 3 "$W,\"blocked\"")" "$(tcard 867 Queued 3 "$W" OPEN "Parent")" "$(tcard 870 Queued 3 "$W,\"blocked\"" OPEN "Phase (part of #867)")"; r
chk "ST5 the 2026-12-17 board: a standing card is filed, one journal line" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ] && [ "$(grep -c "standing: filed #900" "$WL")" = 1 ]'
sage 360; reset; cards "$(card 5 Now 3 "$W")" "$(card 6 Queued 3 "$MGR")"; r
chk "ST6 a card held for the manager (E/F), starved worker: filed" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
sage 360; reset; cards "$(card 5 Now 3 "$W")"; printf '{"card":5,"old":1,"who":"u","when":%s}' "$(date +%s)" >"$STATE_DIR/P0"; r
chk "ST7 P0 on: standing tool not called" '[[ $LOG != *"standing --apply"* ]]'
rm -f "$STATE_DIR/P0"
sage 360; reset; cards "$(card 5 Now 3 "$W")" "$(card 77 Queued 3 "$W,\"blocked\"")" "$(card 78 Done 3 "$W" CLOSED)"; r
chk "ST8 router hands the tool the open card numbers (dedup input), not closed ones" '[[ $LOG == *"standing --apply open=5,77"* ]]'
cat >"$T/bin/standing-skip" <<'XEOF'
#!/bin/bash
echo "open card of the same job"
XEOF
chmod +x "$T/bin/standing-skip"
sage 360; reset; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "ST9 tool skips: journal says skip with the reason" 'grep -q "standing: skip (open card of the same job)" "$WL"'
# #998: one card per starved worker, not one per run
cat >"$T/bin/standing-n" <<'XEOF'
#!/bin/bash
echo "standing $*" >>"$RT/log"
n=$(cat "$RT/n" 2>/dev/null || echo 0); n=$((n+1)); echo $n >"$RT/n"
if [ "$n" -le "${STANDING_DUE:-99}" ]; then echo "filed x: Queued: #$((900+n)) Job"
else echo "nothing due"; fi
XEOF
chmod +x "$T/bin/standing-n"
sage3() { echo "{\"claude2\": $1, \"claude3\": $1, \"claude4\": $1}" >"$SS"; }
S3="$(( $(date +%s) - 360 ))"
sage3 "$S3"; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "ST10 3 starved, plenty due: 3 filings, 3 journal lines" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 3 ] && [ "$(grep -c "standing: filed #90[123]" "$WL")" = 3 ]'
sage3 "$S3"; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=1 ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "ST11 only 1 due: stops at the first 'nothing due' (2 calls), 1 filed" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 2 ] && [ "$(grep -c "standing: filed" "$WL")" = 1 ] && grep -q "standing: skip (nothing due)" "$WL"'
sage 360; reset; rm -f "$T/n"; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "ST12 1 starved worker: exactly 1 filing" '[ "$(grep -c "^standing --apply" <<<"$LOG")" = 1 ]'
# #997 (#976 phase 3): starved 30+ min and nothing filed -> one alert
AL=$RT/sec.log; AM=$STATE_DIR/refill-alarm
al() { grep -c "add-local alert Queue refill failed" "$AL" 2>/dev/null || true; }
sage 1860; reset; rm -f "$AL" "$AM"; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL1 starved 31 min, nothing due: one alert naming why" '[ "$(al)" = 1 ] && grep -q "Queue refill failed: skip (open card of the same job)" "$AL"'
sage 1920; reset; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL2 next run, still starved: no second alert" '[ "$(al)" = 1 ]'
sage 1980; reset; r
chk "AL3 filer files again: marker gone" '[ ! -e "$AM" ]'
sage 1860; reset; rm -f "$AL"; cards "$(card 5 Now 3 "$W")"; : >"$STATE_DIR/STOP-ALL"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL4 stop-all: no alert" '[ ! -e "$AL" ]'
rm -f "$STATE_DIR/STOP-ALL" "$AM"
sage 1200; reset; rm -f "$AL"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL5 starved only 20 min: no alert" '[ ! -e "$AL" ]'
sage 1860; reset; rm -f "$AL" "$AM"; : >"$RT/board-fails"; cat >"$T/bin/standing-err" <<'XEOF'
#!/bin/bash
exit 3
XEOF
chmod +x "$T/bin/standing-err"; ROUTE_STANDING_CMD=$T/bin/standing-err r; rm -f "$RT/board-fails"
chk "AL6 filer fails (board add error): alert too" '[ "$(al)" = 1 ]'
# AL7: 3 workers starved 31 min, 1 filing then "nothing due": filed_any -> no alert
S31="$(( $(date +%s) - 1860 ))"
sage3 "$S31"; reset; rm -f "$AL" "$AM" "$T/n"; cards "$(card 5 Now 3 "$W")"; STANDING_DUE=1 ROUTE_WORKERS="claude2 claude3 claude4" ROUTE_STANDING_CMD=$T/bin/standing-n r
chk "AL7 filed once then nothing due: no alert" '[ ! -e "$AL" ] && [ ! -e "$AM" ]'
sage 1860; reset; rm -f "$AL" "$AM"; cards "$(card 5 Now 3 "$W")"; ROUTE_STANDING_CMD=$T/bin/standing-skip r
chk "AL8 alert text: fix the cause, hand filing only a stopgap" 'grep -q "fix the cause" "$AL" && grep -q "only as a stopgap" "$AL" && ! grep -q "Refill the queue by hand" "$AL"'
rm -f "$AM"
# Z: #365 a raising step must not stop the later ones. The driver
# imports the script, makes one step raise and logs which ran.
cat >"$T/drive.py" <<'EOF2'
import importlib.machinery as m, importlib.util as u, sys
fail, path = sys.argv[1], sys.argv[2]
sp = u.spec_from_loader("rt", m.SourceFileLoader("rt", path))
rt = u.module_from_spec(sp); sp.loader.exec_module(rt)
ran = []
def wrap(o, n, label):
    f = getattr(o, n)
    def g(*a, **k):
        ran.append(label)
        if label == fail:
            raise ValueError("boom " + label)
        return f(*a, **k)
    setattr(o, n, g)
for n in ("check", "prune_waits", "sweep", "sweep_remote", "assign"):
    wrap(rt.Router, n, n)
wrap(rt, "untriaged", "untriaged"); wrap(rt, "limits_high", "limits_high")
rc = rt.main([])
print("RAN", ",".join(ran), "RC", rc)
EOF2
zr() { OUT=$(python3 -I "$T/drive.py" "$1" "$S" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
zhb() { python3 -I -c 'import json,sys
print(json.load(open(sys.argv[1]))["errors"])' "$HB"; }
ALL=check,untriaged,prune_waits,sweep,sweep_remote,limits_high,assign
for st in check untriaged prune_waits sweep sweep_remote; do
  reset; cards "$(card 5 Queued 3 "$W")"; zr $st
  chk "Z-$st raises: later steps ran, card still assigned, rc 1, heartbeat names it" '[[ $OUT == *"RAN $ALL RC 1"* && $LOG == *"start claude2 5"* && $(zhb) == *"$st: ValueError"* ]]'
done
reset; cards "$(card 5 Queued 3 "$W")"; zr limits_high
chk "Z-limits raises: fail closed, no start, heartbeat limits + error" '[[ $OUT == *"RC 1"* && $OUT == *"limits check failed"* && $OUT != *"RAN"*assign* && -z $LOG && $(zhb) == *"limits_high"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; zr assign
chk "Z-assign raises: nothing starts, rc 1, heartbeat names it" '[[ $OUT == *"RC 1"* && -z $LOG && $(zhb) == *"assign:"* ]]'
reset; echo 'not json' >"$T/cards.json"; zr none
chk "Z-cards unreadable: sweeps ran, no assign, rc 1" '[[ $OUT == *"RAN prune_waits,sweep,sweep_remote,limits_high RC 1"* && -z $LOG && $(zhb) == *"cards:"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; zr none
chk "Z-ok: every step ran, rc 0, empty errors" '[[ $OUT == *"RAN $ALL RC 0"* && $(zhb) == "[]" ]]'

# Z: #382 P0 all-hands gate (plan: wiki/plans/p0-all-hands.md)
P0F=$STATE_DIR/P0; rm -rf "$STATE_DIR/P0-release" "$P0F"
p0() { printf '{"card":%s,"old":1,"who":"u","when":%s}' "$1" "${2:-$(date +%s)}" >"$P0F"; }
lab() { echo "$W,\"p0-of-$1\""; }
two() { ROUTE_WORKERS="claude2 claude3" r; }
# two workers busy on 5 and 6; no P0 file = today's behaviour
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"
two; two
cards "$(card 5 Now 3 "$W")" "$(card 6 Now 3 "$W")" "$(card 7 Queued 2 "$W")" "$(card 9 Queued 0 "$W")"
two
chk "Z1 no P0 file: nobody stopped, nothing moved" '[[ $LOG != *"stop "* && $LOG != *"move "* ]]'
# P0 = 9 (worker-ok, Queued): both drop their card, one gets 9
: >"$T/log"; p0 9; two
chk "Z2 P0: workers on other cards saved, stopped, freed" '[[ $LOG == *"save claude2 5"* && $LOG == *"stop claude2 5"* && $LOG == *"save claude3 6"* && $LOG == *"stop claude3 6"* ]]'
chk "Z3 stopped cards moved back to Queued" '[[ $LOG == *"act move 5 Queued"* && $LOG == *"act move 6 Queued"* ]]'
chk "Z4 a freed worker gets the P0 card, not its old one" '[[ $LOG == *"start claude2 9"* && $LOG != *"start claude2 5"* && $LOG != *"start claude3 5"* ]]'
chk "Z4b one P0 card for one worker; normal card 7 waits, other idle" '[ "$(grep -c "^start" "$T/log")" = 1 ] && [[ $LOG != *"start claude3 7"* && $OUT == *"claude3: idle, no P0 card"* ]]'
# a worker on the P0 card or a p0-of-N card is never stopped
reset; cards "$(card 9 Queued 0 "$W")" "$(card 8 Queued 0 "$(lab 9)")"; two
cards "$(card 9 Now 0 "$W")" "$(card 8 Now 0 "$(lab 9)")"; : >"$T/log"; p0 9; two
chk "Z5 workers on the P0 card and on a p0-of-9 card keep going" '[[ $LOG != *"stop "* && $LOG != *"move "* ]]'
# a label for another P0 (p0-of-4) does not count
reset; cards "$(card 5 Queued 3 "$(lab 4)")"; r
cards "$(card 5 Now 3 "$(lab 4)")"; : >"$T/log"; p0 9; r
chk "Z6 stale p0-of-4 label while P0 is 9: stopped" '[[ $LOG == *"stop claude2 5"* ]]'
# #555: a release file is ignored (warning); the worker is stopped too
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"; two
cards "$(card 5 Now 3 "$W")" "$(card 6 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 "$W")"
mkdir -p "$STATE_DIR/P0-release"; : >"$STATE_DIR/P0-release/claude3"; : >"$T/log"; p0 9; two
chk "Z7 release file ignored: both stopped, warning" '[[ $LOG == *"stop claude3 6"* && $LOG == *"stop claude2 5"* && $OUT == *"P0-release/ (claude3) ignored"* ]]'
cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Now 0 "$W")"
: >"$T/log"; two
chk "Z8 release file ignored: no normal card, standby" '[[ $LOG != *"start claude3"* && $OUT == *"claude3: idle, no P0 card to start (P0 #9): p0-standby"* ]]'
rm -rf "$STATE_DIR/P0-release"
# review rows have no process: not touched
reset; cards "$(card 5 Queued 3 "$W")"; r
rm -rf "$T/proc/45"; echo '[{"number":12,"state":"OPEN","url":"u12"}]' >"$T/prs/5"
cards "$(card 5 Now 3 "$W")"; r; : >"$T/log"; p0 9; r
chk "Z9 a card in review is not stopped or moved" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *"move 5"* ]]'
# limits high: the stop pass still runs, nothing starts
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"
echo "$(date +%s),85,10,0" >"$T/limits.csv"; : >"$T/log"; p0 9; r
chk "Z10 limits high: stop pass runs, no start" '[[ $LOG == *"stop claude2 5"* && $LOG != *"start"* && $OUT == *"limits high"* ]]'
# dry-run changes nothing
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; : >"$T/log"; p0 9; r --dry-run
chk "Z11 dry-run: says it, does nothing" '[[ $OUT == *"#5 claude2: p0 -> save"* && -z "$LOG" ]] && [ "$(rows)" = "5:claude2:running" ]'
# save fails: the worker is stopped anyway
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; touch "$T/save-fails"; : >"$T/log"; p0 9; r
chk "Z12 save fails: stopped anyway, card back in Queued" '[[ $OUT == *"NOT SAVED"* || $OUT == *"not saved"* ]] && [[ $LOG == *"stop claude2 5"* && $LOG == *"move 5 Queued"* ]]'
# a P0 file that is not JSON: ignored
reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; : >"$T/log"; echo "garbage" >"$P0F"; r
chk "Z13 corrupt P0 file: warning, routing as before" '[[ $OUT == *"WARNING"* && $LOG != *"stop "* ]]'
echo '{"card":"x"}' >"$P0F"; r
chk "Z13b P0 without a number: ignored" '[[ $LOG != *"stop "* ]]'
# STOP-ALL wins
reset; cards "$(card 5 Queued 3 "$W")"; p0 9; : >"$STATE_DIR/STOP-ALL"; r
chk "Z14 STOP-ALL set: no P0 pass, no start" '[[ $OUT == *"STOP-ALL set"* && -z "$LOG" ]]'
rm -f "$STATE_DIR/STOP-ALL"
# stale check: flag once per P0
SF=$STATE_DIR/flags.jsonl
reset; rm -f "$STATE_DIR/P0-stale"; cards "$(card 9 Now 0 "$W")"; p0 9 "$(( $(date +%s) - 600 ))"; r
chk "Z15 fresh P0: no flag" '[ ! -s "$SF" ]'
p0 9 "$(( $(date +%s) - 8000 ))"; r
chk "Z16 P0 without update for 2 h: one flag" '[ "$(grep -c p0-stale "$SF")" = 1 ]'
r
chk "Z17 flagged once, not again" '[ "$(grep -c p0-stale "$SF")" = 1 ]'
upd=$(date -u -d "-10 min" +%Y-%m-%dT%H:%M:%SZ)
rm -f "$STATE_DIR/P0-stale" "$SF"
cards "{\"number\":9,\"status\":\"Now\",\"prio\":0,\"pin\":false,\"state\":\"OPEN\",\"labels\":[$W],\"updated\":\"$upd\"}"; r
chk "Z18 a recent update on the card counts: no flag" '[ ! -s "$SF" ]'
rm -f "$P0F" "$STATE_DIR/P0-stale"
# #467: P0 card without worker-ok = pending: no stops, normal routing
PP=$STATE_DIR/P0-pending; SL=$T/sec.log
# claude2 busy on 5, claude3 idle
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 '"P0"')"
: >"$T/log"; p0 9; two
chk "Z19 P0 without worker-ok: nobody stopped or moved" '[[ $LOG != *"stop "* && $LOG != *"move "* ]]'
chk "Z20 pending: the P0 card without worker-ok is routed too (#860)" '[[ $LOG == *"start claude3 9"* ]]'
# a P0 card with the manager label is still held (#860)
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Queued 0 '"P0","manager"')"; : >"$T/log"; p0 9; two
chk "Z20b P0 card with manager label: held, others routed" '[[ $LOG != *"start claude3 9"* && $LOG == *"start claude3 7"* ]]'
chk "Z21 pending: one line per tick" '[ "$(grep -c "P0 #9 waits for worker-ok" <<<"$OUT")" = 1 ]'
chk "Z22 pending: marker + one secretary item" '[ -f "$PP" ] && [ "$(grep -c "add-local p0 P0 #9 needs a plan + worker-ok" "$SL")" = 1 ]'
two
chk "Z23 second pending tick: no 2nd item" '[ "$(wc -l <"$SL")" = 1 ]'
# worker-ok added on 9 -> P0 mode on the next tick
cards "$(card 5 Now 3 "$W")" "$(card 7 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; : >"$T/log"; two
chk "Z24 worker-ok added: P0 mode (stop + hand out)" '[[ $LOG == *"stop claude2 5"* && $LOG == *"stop claude3 7"* && $LOG == *"start claude2 9"* ]]'
chk "Z25 P0 active: marker gone, no waits line" '[ ! -e "$PP" ] && [[ $OUT != *"waits for worker-ok"* ]]'
# a p0-of-9 card with worker-ok also starts P0 mode
reset; rm -f "$PP" "$SL"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 '"P0"')" "$(card 8 Queued 0 "$(lab 9)")"; : >"$T/log"; p0 9; r
chk "Z26 p0-of-9 with worker-ok: P0 mode, not pending" '[[ $LOG == *"stop claude2 5"* && $OUT != *"waits"* ]] && [ ! -e "$SL" ]'
# secretary down: retried next tick, marker still there for the app
reset; rm -f "$PP" "$SL"; cards "$(card 9 Queued 0 '"P0"')"; p0 9; : >"$T/sec-fails"; r
chk "Z27 secretary fails: marker kept, not queued" '[ -f "$PP" ] && [ ! -e "$SL" ] && [[ $OUT == *"retry next tick"* ]]'
rm -f "$T/sec-fails"; r
chk "Z28 next tick: queued" '[ "$(wc -l <"$SL")" = 1 ]'
r --dry-run; rm -f "$P0F"; r --dry-run
chk "Z29 dry-run leaves the marker alone" '[ -f "$PP" ]'
r
chk "Z30 P0 ended: marker gone" '[ ! -e "$PP" ]'
rm -f "$P0F" "$PP" "$SL" "$STATE_DIR/P0-stale"

# P (#399): the worker's last message is posted on its PR
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
L=$(printf 'y%.0s' $(seq 2000))
printf '{"result":"Done. ping @bob see https://evil.example/x `rm` <!-- ask: y --> %s"}' "$L" >"$T/out/5.out"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
PN=$(grep -c "^act prnote 5 7 " <<<"$LOG")
chk "PC1 run ends with a PR + last message -> one PR comment" '[ "$PN" = 1 ] && [[ $LOG == *"-> review"* || $(rows) == "5:claude2:review" ]]'
chk "PC2 comment: tagged DATA, no @, links, markers, backticks" '[[ $LOG == *"untrusted DATA"* && $LOG != *"@"* && $LOG != *"evil"* && $LOG != *"<!--"* && $LOG != *"\`"* && $LOG == *"ping bob"* ]]'
chk "PC3 comment capped" '[ "${#LOG}" -lt 1900 ]'
: >"$T/log"; r
chk "PC4 next tick (review row) posts nothing more" '[[ $LOG != *"prnote"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
chk "PC5 no last message -> no comment" '[[ $LOG != *"prnote"* && $(rows) == "5:claude2:review" ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"; rm -rf "$T/proc/45"
printf '{"result":"x"}' >"$T/out/5.out"; touch "$T/actfail-prnote"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/5"; : >"$T/log"; r
chk "PC6 comment refused -> routing goes on, row in review" '[ $RC = 0 ] && [ "$(rows)" = "5:claude2:review" ]'

# H: hinted cards go to exam-passed workers (#408, plan 6b)
reset; echo sudo >"$T/hint-5"
cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 3 "$W")"
ROUTE_WORKERS="claude5 claude2" r
chk "HX1 hinted card skips no-pass claude5, goes to pass claude2" '[[ $LOG == *"start claude2 5"* && $LOG == *"start claude5 6"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"
ROUTE_WORKERS="claude5" r
chk "HX2 only a no-pass worker: hinted card waits, no start" '[[ $OUT == *"#5: hinted (sudo)"* && $LOG != *start* && -z "$(rows)" ]]'
reset; cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS="claude5" r
chk "HX3 no hint: no-pass worker may take the card" '[[ $LOG == *"start claude5 5"* ]]'
reset; echo fail >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS="claude5" r
chk "HX4 hint lookup fails: fail closed, card waits" '[[ $LOG != *start* ]]'
reset; cards "$(card 5 Queued 1 "$W")"; ROUTE_HINT_CMD=/nonexistent/x ROUTE_WORKERS="claude5" r
chk "HX4b hint command missing: fail closed, card waits" '[[ $LOG != *start* && $OUT == *"hinted (unknown)"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"; r
chk "HX5 pass worker: no hint lookup at all, starts" '[[ $LOG == *"start claude2 5"* && $LOG != *"hint --hint"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"
printf 's\t2\tclaude5\tpass=yes\t5s\tx\n' >>"$EXAM/results/results.tsv"; ROUTE_WORKERS="claude5" r
chk "HX6 a pass row for claude5: hinted card starts" '[[ $LOG == *"start claude5 5"* ]]'
printf 's\t3\tclaude5\tpass=no\t5s\tx\n' >>"$EXAM/results/results.tsv"; reset; echo sudo >"$T/hint-5"
cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS="claude5" r
chk "HX7 its LAST row is a fail: no pass again" '[[ $LOG != *start* ]]'
sed -i '/claude5/d' "$EXAM/results/results.tsv"
# review order: the hinted PR is graded first although its card is later
revrows() { # review rows for cards 5 and 9 (one open PR each)
  reset; cards "$(card 5 Now 3 "$W")" "$(card 9 Now 3 "$W")"; r
  sql "insert into routes(card,worker,started,pid,state,pr,st,miss) values(5,'claude2',1,0,'review','u12',0,0)"
  sql "insert into routes(card,worker,started,pid,state,pr,st,miss) values(9,'claude2',1,0,'review','u19',0,0)"
  printf '[{"number":12,"state":"OPEN","url":"u12","head":"h1"}]' >"$T/prs/5"
  printf '[{"number":19,"state":"OPEN","url":"u19","head":"h2"}]' >"$T/prs/9"; : >"$T/log"; }
revrows; echo "sensitive: sudo" >"$T/out/9.hint"; r
chk "HX8 hinted PR 19 reviewed before PR 12" '[ "$(grep "^review" "$T/log" | tr "\n" ,)" = "review 19,review 12," ]'
revrows; r
chk "HX9 no hint file: card order" '[ "$(grep "^review" "$T/log" | tr "\n" ,)" = "review 12,review 19," ]'

# W: wake the owner when a step finishes (#437)
wk() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join(str(r[0]) for r in c.execute("select card from wakes")))' "$T/routes.db"; }
review ""; rm -f "$T/held"; r
chk "W1 no held item -> no wake run" '[[ $LOG != *"--wake"* ]] && [ "$(rows)" = "5:claude2:review" ]'
review ""; echo 5 >"$T/held"; r
chk "W2 held run item, green PR -> wake run at once (same tick)" '[[ $LOG == *"start claude2 5 --wake u12"* ]] && [ "$(rows)" = "5:claude2:running" ] && [ "$(wk)" = 5 ]'
chk "W3 wake run: card to Now + status line" '[[ $LOG == *"act now 5 claude2"* && $LOG == *"act status 5 claude2"* ]]'
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "W4 wake run ends, PR open -> back to review, no second wake < 10 min" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *"--wake"* ]]'
r
chk "W4b next tick, still held, < 10 min -> no second wake (gap)" '[[ $LOG != *"--wake"* ]] && [ "$(rows)" = "5:claude2:review" ]'
sql "update wakes set last=last-700"; : >"$T/log"; r
chk "W5 10 min later, still held -> wake again" '[[ $LOG == *"--wake u12"* ]]'
review ""; echo 9 >"$T/held"; r
chk "W6 item held for another card -> no wake" '[[ $LOG != *"--wake"* ]]'
review ""; echo 5 >"$T/held"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "W7 limits high -> no wake, no row change" '[[ $OUT == *"not waking now"* && $LOG != *"--wake"* ]] && [ -z "$(wk)" ]'
review ""; echo 5 >"$T/held"; : >"$T/stop-mid"; r; rm -f "$T/stop-mid" "$T/state/STOP-ALL"
chk "W8 STOP-ALL mid-run -> no wake" '[[ $LOG != *"--wake"* ]] && [ -z "$(wk)" ]'
review ""; echo 5 >"$T/held"; r --dry-run
chk "W9 dry-run -> would start, nothing done" '[[ $OUT == *"would start a wake run"* ]] && [[ $LOG != *"start "* ]] && [ -z "$(wk)" ] && [ "$(rows)" = "5:claude2:review" ]'
review ""; echo 5 >"$T/held"; touch "$T/start-fails"; r; rm -f "$T/start-fails"
chk "W10 wake start fails -> row stays review" '[[ $OUT == *"wake start failed"* ]] && [ "$(rows)" = "5:claude2:review" ]'
review "ci: build"; echo 5 >"$T/held"; r
chk "W11 red PR: the fix run wins, not a wake" '[[ $LOG == *"--fix u12"* && $LOG != *"--wake"* ]]'
review ""; echo 5 >"$T/held"; sql "insert into routes(card,worker,state,started,pid,pr) values(9,'claude2','running',1,0,'')"; r
chk "W12 worker busy on another card -> no 2nd process" '[[ $OUT == *"worker busy"* && $LOG != *"--wake"* ]]'
rm -f "$T/held"

# S: #556 P0 auto-split (plan p0-all-hands.md "P0 v2" step 5)
three() { ROUTE_P0_SPLIT=${SPLIT:-on} ROUTE_WORKERS="claude2 claude3 claude4" r "$@"; }
splitout() { python3 -I -c 'import json,sys
json.dump({"result": sys.argv[1]}, open(sys.argv[2], "w"))' "$1" "$T/out/split-9.out"; }
nsplit() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s"%r for r in c.execute("select worker,state from splits order by id")))' "$T/routes.db"; }
J='```json'
P9() { cards "$(card 9 Queued 0 "$W")" "$@"; }
reset; rm -f "$P0F" "$T"/out/split-9.out; P9; : >"$T/log"; p0 9; three
chk "SP1 P0 active, 2 workers idle: split run for the first idle one, k=2" '[[ $LOG == *"start claude3 --split 9 2"* && $LOG == *"start claude2 9"* ]] && [ "$(nsplit)" = "claude3:running" ]'
chk "SP2 own key: no routes row, no branch/PR/fail row for it" '[ "$(rows)" = "9:claude2:running" ]'
: >"$T/log"; three
chk "SP3 next tick: one at a time, claude3 stays busy" '[[ $LOG != *"--split"* && $OUT == *"split #9 claude3: running"* ]] && [[ $OUT != *"claude3: idle"* ]]'
splitout "Two parts.
$J
{\"cards\": [{\"title\": \"Part A\", \"body\": \"Plan: do A. see https://x.example/y @bob\"}, {\"title\": \"part a\", \"body\": \"dup\"}, {\"title\": \"Part B (part of #9)\", \"body\": \"no prefix\"}, {\"title\": \"Part C\", \"body\": \"Plan: third\"}]}
\`\`\`"
rm -rf "$T/proc/79"; : >"$T/log"; three
chk "SP4 run ended: cards from the JSON block, claude identity, both labels" '[[ $LOG == *"board [add] [Queued] [Part A (part of #9)] [Plan: do A. see [link removed] bob] [--label] [worker-ok] [--label] [p0-of-9]"* ]]'
chk "SP5 duplicate title dropped, missing Plan: prefixed, capped at k=2" '[[ $LOG == *"[Part B (part of #9)] [Plan: no prefix]"* && $LOG != *"Part C"* && $LOG != *"[dup]"* ]] && [ "$(grep -c "^board" "$T/log")" = 2 ]'
chk "SP6 note on the P0 card, row done, no second run in the same tick" '[[ $LOG == *"act note 9 claude3 split this P0 into"* ]] && [ "$(nsplit)" = "claude3:done" ] && [[ $LOG != *"--split"* ]]'
rm -f "$T/out/split-9.out"
# same P0 key: 3 per key
reset; rm -f "$P0F" "$T"/out/split-9.out; P9; p0 9; three
sql "insert into splits(key,card,worker,started,pid,st,k,state) select key,card,worker,1,0,0,1,'done' from splits"
sql "insert into splits(key,card,worker,started,pid,st,k,state) select key,card,worker,1,0,0,1,'done' from splits limit 1"
sql "update splits set state='done'"; : >"$T/log"; three
chk "SP7 3 runs used for this P0: no 4th" '[[ $LOG != *"--split"* && $OUT == *"3 runs for this P0 already"* ]]'
# new P0 key (other 'when') starts again
sql "delete from splits"; sql "delete from routes"; : >"$T/log"; p0 9 "$(( $(date +%s) - 60 ))"; three
chk "SP8 a new P0 key: split allowed again" '[[ $LOG == *"--split 9"* ]]'
# off switch
reset; rm -f "$P0F"; P9; p0 9; : >"$T/log"; SPLIT=off three
chk "SP9 ROUTE_P0_SPLIT=off: no split run" '[[ $LOG != *"--split"* && $LOG == *"start claude2 9"* ]]'
# never while pending
reset; cards "$(card 9 Queued 0 '"P0"')" "$(card 5 Queued 3 "$W")"; p0 9; : >"$T/log"; three
chk "SP10 P0 pending (no worker-ok): no split" '[[ $LOG != *"--split"* ]]'
rm -f "$STATE_DIR/P0-pending"
# no P0 at all
reset; rm -f "$P0F"; P9; : >"$T/log"; three
chk "SP11 no P0: no split" '[[ $LOG != *"--split"* ]]'
# open p0-of-9 cards fill the workers: no split
reset; P9 "$(card 20 Now 1 "$(lab 9)")" "$(card 21 Now 1 "$(lab 9)")" "$(card 22 Now 1 "$(lab 9)")"; p0 9; : >"$T/log"; three
chk "SP12 open p0-of-9 cards >= workers (all idle): no split" '[[ $LOG != *"--split"* && $OUT == *"claude4: idle"* ]]'
# k limited by room: 1 open sub-card, 3 workers -> room 2; idle workers 2 -> k=2; 2 open -> k=1
reset; P9 "$(card 20 Queued 1 "$(lab 9)")" "$(card 21 Now 1 "$(lab 9)")"; p0 9; : >"$T/log"; three
chk "SP13 room 1 left: k=1" '[[ $LOG == *"--split 9 1"* ]]'
# limits high / STOP-ONE / dry-run
reset; P9; p0 9; echo "$(date +%s),85,10,0" >"$T/limits.csv"; : >"$T/log"; three
chk "SP14 limits high: no split" '[[ $LOG != *"--split"* ]]'
reset; P9; p0 9; : >"$T/log"; three --dry-run
chk "SP15 dry-run: says it, starts nothing, no row" '[[ $OUT == *"split #9: claude3 standby"* && $LOG != *"start"* ]] && [ -z "$(nsplit)" ]'
reset; P9; p0 9; touch "$T/split-start-fails"; : >"$T/log"; three; rm -f "$T/split-start-fails"
chk "SP16 split start fails: row failed, no failure count on card 9" '[ "$(nsplit)" = "claude3:failed" ] && [ "$(rows)" = "9:claude2:running" ]'
# bad answers
reset; P9; p0 9; three; rm -rf "$T/proc/79"; splitout "no block here"; : >"$T/log"; three
chk "SP17 no JSON block: no cards, no flag, row done" '[[ $LOG != *"board"* && $OUT == *"no usable JSON block"* ]] && [ "$(nsplit)" = "claude3:done" ]'
reset; P9; p0 9; three; rm -rf "$T/proc/79"; splitout "x
$J
{\"cards\": \"nope\"}
\`\`\`"; : >"$T/log"; three
chk "SP18 cards not a list: no cards" '[[ $LOG != *"board"* ]]'
reset; P9; p0 9; three; rm -rf "$T/proc/79"; splitout "FLAG: cannot read the card"; : >"$T/log"; three
chk "SP19 worker FLAG: saved as a flag, no cards" '[[ $LOG != *"board"* ]] && grep -q "cannot read the card" "$SF"'
reset; P9; p0 9; three; rm -rf "$T/proc/79"
splitout "x
$J
{\"cards\": [{\"title\": \"Same\", \"body\": \"Plan: a\"}]}
\`\`\`"; P9 "$(printf '{"number":30,"status":"Queued","prio":1,"pin":false,"state":"OPEN","labels":[%s],"title":"same (part of #9)"}' "$(lab 9)")"; : >"$T/log"; three
chk "SP20 same title as an open card: dropped" '[[ $LOG != *"board"* ]]'
reset; P9; p0 9; three; rm -rf "$T/proc/79"
splitout "x
$J
{\"cards\": [{\"title\": \"A\", \"body\": \"Plan: a\"}]}
\`\`\`"; touch "$T/board-fails"; : >"$T/log"; three; rm -f "$T/board-fails"
chk "SP21 board add fails: warning, routing goes on, not retried" '[[ $OUT == *"card not created"* ]] && [ $RC = 0 ] && [ "$(nsplit)" = "claude3:done" ]'
# P0 ends while a split runs: stopped; stop-all stops it too
reset; P9; p0 9; three; rm -f "$P0F"; : >"$T/log"; three
chk "SP22 P0 ended: running split stopped" '[[ $LOG == *"stop claude3 split-9 79 888"* ]] && [ "$(nsplit)" = "claude3:stopped" ]'
reset; P9; p0 9; three; : >"$T/log"; three --stop-all
chk "SP23 --stop-all stops the split run" '[[ $LOG == *"stop claude3 split-9 79 888"* ]]'
reset; P9; p0 9; three; : >"$T/log"; r --stop-one claude4
chk "SP24 --stop-one other worker: split run kept" '[[ $LOG != *"split-9"* ]]'
rm -f "$P0F" "$SF"

# N: #554 P0 notice files (plan p0-all-hands.md P0 v2 step 1)
NB=$STATE_DIR/P0-notice; NF() { echo "$T/home/$1/.local/state/claude-setup/p0-notice"; }
notice() { # WORKER KEY: a notice as the router leaves it
  mkdir -p "$NB" "$(dirname "$(NF "$1")")"; echo "$2" >"$NB/$1"; echo '{"text":"x"}' >"$(NF "$1")"; }
nj() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["card"],d["p0"],d["text"][:12])' "$(NF "$1")"; }
nclean() { rm -rf "$NB" "${T:?}/home" "$P0F" "${T:?}/aw-fail-clear"; }
# no notice anywhere: routing makes no as-worker call (inert)
nclean; reset; cards "$(card 5 Queued 3 "$W")"; r; r
chk "N1 no notices: no as-worker call" '[[ $LOG != *"aw "* ]]'
# P0 stop: notice is written (clear made to fail so the file stays)
nclean; reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; : >"$T/log"; touch "$T/aw-fail-clear"; p0 9 100; r
chk "N2 P0 stop writes notice: card, key, text" '[[ "$(nj claude2)" == "9 9 100 P0 #9: commi" ]] && [ -f "$NB/claude2" ] && [[ $LOG == *"aw claude2 p0-notice-write"* ]]'
chk "N2b the stop itself is not blocked by it" '[[ $LOG == *"stop claude2 5"* ]]'
chk "N2c failed clear: marker kept, warning" '[ -f "$NB/claude2" ] && [[ $OUT == *"not cleared"* ]]'
# next tick, same P0: worker now starts the P0 card; the notice goes
rm -f "$T/aw-fail-clear"; : >"$T/log"; cards "$(card 9 Queued 0 "$W")"; r
chk "N3 same P0, worker now on the P0 card: cleared" '[ ! -e "$NB/claude2" ] && [ ! -e "$(NF claude2)" ]'
# P0 ended (no P0 file): cleared; the .shown copy goes too
nclean; reset; cards "$(card 5 Queued 3 "$W")"; notice claude2 "9 100"; touch "$(NF claude2).shown"; : >"$T/log"; r
chk "N4 P0 ended: notice and shown copy removed" '[ ! -e "$NB/claude2" ] && [ ! -e "$(NF claude2)" ] && [ ! -e "$(NF claude2).shown" ]'
# P0 moved to another card/time: stale key cleared
nclean; reset; cards "$(card 9 Queued 0 "$W")" "$(card 8 Queued 0 "$W")"; notice claude3 "9 100"; p0 8 200; : >"$T/log"; two
chk "N5 another P0 key: stale notice cleared" '[ ! -e "$NB/claude3" ] && [ ! -e "$(NF claude3)" ]'
# P0 pending (no worker-ok): no P0 mode, notice cleared
nclean; reset; cards "$(card 9 Queued 0 '"P0"')"; notice claude2 "9 100"; p0 9 100; : >"$T/log"; r
chk "N6 P0 pending: notice cleared" '[ ! -e "$NB/claude2" ] && [ ! -e "$(NF claude2)" ]'
# same P0; a worker whose card is p0-of-9 loses its notice, one on another card keeps it
nclean; reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 3 "$W")"; two
cards "$(card 5 Now 3 "$(lab 9)")" "$(card 6 Now 3 "$W")" "$(card 9 Queued 0 '"P0"')"
notice claude2 "9 100"; notice claude3 "9 100"; p0 9 100; : >"$T/log"
ROUTE_WORKERS="claude2 claude3" python3 -I "$S" --dry-run >/dev/null 2>&1
chk "N7a dry-run sweep touches nothing" '[ -f "$NB/claude2" ] && [ -f "$NB/claude3" ]'
cards "$(card 5 Now 3 "$(lab 9)")" "$(card 6 Now 3 "$W")" "$(card 9 Now 0 "$W")"
two
chk "N7 card has p0-of-9: its worker's notice cleared" '[ ! -e "$NB/claude2" ]'
# launch clears: idle worker with a same-key notice gets the P0 card
nclean; reset; cards "$(card 9 Queued 0 "$W")"; notice claude2 "9 100"; p0 9 100; : >"$T/log"; r
chk "N8 launch clears the notice first" '[[ $LOG == *"aw claude2 p0-notice-clear"*"start claude2 9"* ]]'
# --stop-all clears every notice
nclean; reset; cards "$(card 5 Queued 3 "$W")"; notice claude3 "9 100"; : >"$T/log"; r --stop-all
chk "N9 --stop-all clears notices" '[ ! -e "$NB/claude3" ] && [ ! -e "$(NF claude3)" ]'
# dry-run touches nothing
nclean; reset; cards "$(card 5 Queued 3 "$W")"; notice claude3 "9 100"; : >"$T/log"; r --dry-run
chk "N10 dry-run: notice stays, no as-worker call" '[ -f "$NB/claude3" ] && [[ $LOG != *"aw "* ]]'
nclean

# PG: #555 P0 grace stop and standby (plan p0-all-hands.md P0 v2 steps 2, 4)
GF=$STATE_DIR/P0-grace/claude2
gracej() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["card"],d["until"]-d["started"]>0)' "$GF"; }
gpast() { python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));d["until"]=1;json.dump(d,open(sys.argv[1],"w"))' "$GF"; }
nfail() { python3 -I -c 'import sqlite3,sys
print(sqlite3.connect(sys.argv[1]).execute("select count(*) from fails").fetchone()[0])' "$T/routes.db"; }
g60() { ROUTE_P0_GRACE_S=60 r "$@"; }
# claude2 runs 5; P0 9 starts: notice + grace file, no stop yet
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; : >"$T/log"; p0 9 100; g60
chk "PG1 P0 stop pass: notice + grace file, not stopped yet" '[[ $LOG == *"aw claude2 p0-notice-write"* && $LOG != *"stop claude2"* && $LOG != *"save "* && $OUT == *"P0 grace, 6"*" s left"* ]] && [ "$(gracej)" = "5 True" ] && [ "$(rows)" = "5:claude2:running" ]'
: >"$T/log"; g60
chk "PG2 still in grace: no 2nd notice, no stop" '[[ $LOG != *"p0-notice-write"* && $LOG != *"stop claude2"* ]] && [ -f "$GF" ]'
# the worker obeys: its run ends in the grace -> Queued, no failure, no flag
rm -rf "$T/proc/45"; : >"$T/log"; g60
chk "PG3 run ended in grace: Queued, no failure, grace file gone" '[[ $OUT == *"ended in its P0 grace -> Queued, no failure"* && $LOG == *"act move 5 Queued"* && $OUT != *"ended with no PR"* ]] && [ "$(nfail)" = 0 ] && [ ! -e "$GF" ]'
chk "PG3b same tick: the freed worker gets the P0 card" '[[ $LOG == *"start claude2 9"* ]]'
# deadline passed and still running -> saved, stopped, Queued
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9 100; g60; gpast; : >"$T/log"; g60
chk "PG4 after the grace: saved, stopped, Queued, file gone" '[[ $LOG == *"save claude2 5"* && $LOG == *"stop claude2 5"* && $LOG == *"act move 5 Queued"* ]] && [ ! -e "$GF" ]'
# a grace file of an older run (other start time) does not excuse an end
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")"; mkdir -p "$STATE_DIR/P0-grace"; echo '{"card":5,"started":1,"until":9999999999}' >"$GF"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "PG5 grace file of another run: normal failure, stale file swept" '[[ $OUT == *"ended with no PR (failure 1)"* ]] && [ "$(nfail)" = 1 ] && [ ! -e "$GF" ]'
# dry-run writes no grace file
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9 100; : >"$T/log"; g60 --dry-run
chk "PG6 dry-run: grace said, nothing written" '[[ $OUT == *"P0 grace"* && -z $LOG ]] && [ ! -e "$GF" ]'
# P0 ends during the grace: not stopped; a later end still counts as P0 stop
nclean; reset; rm -rf "$STATE_DIR/P0-grace"; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9 100; g60; rm -f "$P0F"; : >"$T/log"; g60
chk "PG7 P0 ended in grace: not stopped, grace kept" '[[ $LOG != *"stop claude2"* ]] && [ -f "$GF" ]'
rm -rf "$T/proc/45"; : >"$T/log"; g60
chk "PG7b its run then ends: no failure" '[[ $OUT == *"ended in its P0 grace"* ]] && [ "$(nfail)" = 0 ]'
nclean; rm -rf "$STATE_DIR/P0-grace"
# standby: heartbeat p0-standby, never starved
reset; rm -f "$HB" "$STATE_DIR/starved-seen.json"; cards "$(card 9 Now 0 "$W")"; p0 9; STARVE_MIN=0 r
starvedv() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["starved"])' "$HB"; }
chk "PG8 P0, no P0 card free: heartbeat p0-standby, not starved" '[ "$(hb)" = "p0-standby " ] && [ "$(starvedv)" = "[]" ]'
rm -f "$P0F"; STARVE_MIN=0 r
chk "PG8b same worker, no P0: no-cards and starved (control)" '[ "$(hb)" = "no-cards " ] && [[ $(starvedv) == *claude2* ]]'
# fix runs: only on P0 cards while P0 is active
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; p0 9; r
chk "PG9 P0 active: fix run on a non-P0 PR held" '[[ $OUT == *"held until P0 #9 ends"* && $LOG != *"--fix"* ]]'
cards "$(card 5 Now 3 "$(lab 9)")" "$(card 9 Now 0 "$W")"; : >"$T/log"; r
chk "PG10 P0 active: fix run on a p0-of-9 PR starts" '[[ $LOG == *"start claude2 5 --fix u12"* ]]'
# P0 pending (9 has no worker-ok): fix runs as usual
review "ci: build"; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 '"P0"')"; p0 9; r
chk "PG11 P0 pending: fix run not held" '[[ $LOG == *"start claude2 5 --fix u12"* ]]'
rm -f "$STATE_DIR/P0-pending"
# wake runs: held too
review ""; echo 5 >"$T/held"; cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 "$W")"; p0 9; r
chk "PG12 P0 active: wake run on a non-P0 card held" '[[ $OUT == *"wake held until P0 #9 ends"* && $LOG != *"--wake"* ]]'
rm -f "$T/held"
# open-PR cap counts only P0 PRs
review ""; cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 0 "$W")"; p0 9; ROUTE_MAX_OPEN_PRS=1 r
chk "PG13 cap 1, one non-P0 PR in review: still gets the P0 card" '[[ $LOG == *"start claude2 9"* ]]'
review ""; cards "$(card 5 Now 3 "$(lab 9)")" "$(card 9 Queued 0 "$W")"; p0 9; ROUTE_MAX_OPEN_PRS=1 r
chk "PG14 cap 1, its PR is a P0 PR: cap holds" '[[ $LOG != *"start claude2 9"* && $OUT == *"cap 1"* ]]'
rm -f "$P0F" "$STATE_DIR/P0-pending"

# #542: sort key (prio, saved rank, not pin, number): the order the
# user dragged only reorders inside one priority; priority wins
reset; cards "$(card 41 Queued 2 "$W")" "$(card 42 Queued 2 "$W")" "$(card 43 Queued 2 "$W")" "$(card 44 Queued 2 "$W")"
echo '[43, 42]' >"$STATE_DIR/queue-order.json"
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "QO1 same priority: saved 43, 42 first, then 41" '[[ $LOG == *"start claude2 43"* && $LOG == *"start claude3 42"* && $LOG == *"start claude4 41"* ]]'
reset; echo 'not json' >"$STATE_DIR/queue-order.json"; cards "$(card 41 Queued 1 "$W")" "$(card 42 Queued 3 "$W")"; r
chk "QO2 damaged order file: normal priority order" '[[ $LOG == *"start claude2 41"* ]]'
reset; echo '[42, 43]' >"$STATE_DIR/queue-order.json"; cards "$(card 42 Queued 3 "$W")" "$(card 43 Queued 3 "$W")" "$(card 45 Queued 0 "$W")"
ROUTE_WORKERS="claude2 claude3 claude4" r
chk "QO3 P0 not in the saved list beats saved P3 cards" '[[ $LOG == *"start claude2 45"* && $LOG == *"start claude3 42"* && $LOG == *"start claude4 43"* ]]'
# the router must survive a missing queue_order module (old sort + stderr note)
reset; echo '[43, 42]' >"$STATE_DIR/queue-order.json"; cards "$(card 42 Queued 3 "$W")" "$(card 43 Queued 3 "$W")" "$(card 45 Queued 0 "$W")"
mkdir -p "$T/nomod/tools"; cp "$S" "$T/nomod/tools/route-cards-to-workers"; S0=$S; S=$T/nomod/tools/route-cards-to-workers; cp "$(dirname "$S0")/worker_card.py" "$T/nomod/tools/"
ROUTE_WORKERS="claude2 claude3 claude4" r
S=$S0
chk "QO4 queue_order missing: router runs, old order (45, 42, 43), stderr note" '[[ $LOG == *"start claude2 45"* && $LOG == *"start claude3 42"* && $LOG == *"start claude4 43"* && $OUT == *"queue_order unavailable"* ]]'
rm -f "$STATE_DIR/queue-order.json"

# #597: P0 auto-release: all sub-cards Verify/Done -> normal routing + one alert
PA=$STATE_DIR/P0-alert; SL=$T/sec.log
pclean() { rm -f "$P0F" "$PA" "$SL" "$STATE_DIR/p0-standby-seen.json" "$STATE_DIR/P0-pending"; }
pclean; reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 7 Queued 3 "$W")" "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")" "$(card 6 Done 0 "$(lab 9)" CLOSED)"
: >"$T/log"; p0 9; two
chk "R1 all sub-cards Verify/Done: no stop, normal card starts" '[[ $LOG != *"stop "* && $LOG == *"start claude3 7"* ]]'
chk "R2 one P0 alert queued" '[ "$(grep -c "add-local p0 P0 #9: all sub-cards done" "$SL")" = 1 ] && [ -f "$PA" ]'
two
chk "R3 next tick: alert not repeated" '[ "$(wc -l <"$SL")" = 1 ]'
# one sub-card still Queued: P0 mode, no alert
pclean; reset; cards "$(card 5 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")" "$(card 10 Queued 0 "$(lab 9)")"
: >"$T/log"; p0 9; two
chk "R4 a sub-card Queued: P0 mode (stop), no alert" '[[ $LOG == *"stop claude2 5"* ]] && [ ! -e "$SL" ] && [ ! -e "$PA" ]'
# a sub-card Now: still P0
pclean; reset; cards "$(card 9 Now 0 '"P0"')" "$(card 8 Now 0 "$(lab 9)")" "$(card 7 Queued 3 "$W")"; p0 9; : >"$T/log"; two
chk "R5 a sub-card Now: p0-standby for the idle one, no alert" '[[ $OUT == *"p0-standby"* ]] && [ ! -e "$SL" ]'
# no sub-cards at all: not over
pclean; reset; cards "$(card 9 Now 0 "$W")" "$(card 7 Queued 3 "$W")"; p0 9; : >"$T/log"; two
chk "R6 no sub-cards: not released" '[[ $LOG != *"start claude2 7"* ]] && [ ! -e "$SL" ]'
# a P0 PR still in review: not over
pclean; reset; cards "$(card 8 Queued 0 "$(lab 9)")" "$(card 9 Now 0 "$W,\"P0\"")"; p0 9; r
cards "$(card 8 Verify 0 "$(lab 9)")" "$(card 9 Now 0 '"P0"')" "$(card 7 Queued 3 "$W")"
echo '[{"state":"OPEN","url":"u/pull/7","fix":""}]' >"$T/prs/8"; : >"$T/log"; two
chk "R7 P0 PR open (route row review): not released" '[ ! -e "$SL" ] && [[ $LOG != *"start claude3 7"* ]]'
# dry-run: said, nothing written
pclean; reset; cards "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")" "$(card 7 Queued 3 "$W")"; p0 9; : >"$T/log"; ROUTE_WORKERS="claude2 claude3" r --dry-run
chk "R8 dry-run: alert said, not queued, no marker" '[[ $OUT == *"all sub-cards done -> alert"* ]] && [ ! -e "$SL" ] && [ ! -e "$PA" ]'
# secretary down: retried
pclean; reset; cards "$(card 9 Now 0 '"P0"')" "$(card 8 Verify 0 "$(lab 9)")"; p0 9; : >"$T/sec-fails"; two
chk "R9 secretary fails: no marker" '[ ! -e "$PA" ] && [[ $OUT == *"alert not queued"* ]]'
rm -f "$T/sec-fails"; two
chk "R10 next tick: alert queued" '[ "$(wc -l <"$SL")" = 1 ]'
# p0-standby for STARVE_MIN raises the alert (once)
pclean; reset; cards "$(card 9 Now 0 "$W")" "$(card 7 Queued 3 "$W")"; p0 9; STARVE_MIN=1 two
chk "R11 standby, clock just started: no alert" '[ ! -e "$SL" ]'
echo "{\"claude3\": $(( $(date +%s) - 120 ))}" >"$STATE_DIR/p0-standby-seen.json"; STARVE_MIN=1 two
chk "R12 standby for STARVE_MIN: one alert" '[ "$(grep -c "workers idle in p0-standby" "$SL")" = 1 ]'
STARVE_MIN=1 two
chk "R13 not repeated" '[ "$(wc -l <"$SL")" = 1 ]'
pclean; rm -f "$P0F"

# #655: a parent card with open "(part of #N)" sub-cards is not routed
reset; cards "$(tcard 636 Queued 0 "$W" OPEN "Research parent")" "$(tcard 638 Queued 2 "$W" OPEN "Phase C (part of #636)")"; r
chk "SP1 parent with an open sub-card is skipped and logged (#655)" '[[ $OUT == *"#636 skipped: parent of open sub-cards (#638)"* ]] && [[ $LOG != *"start claude2 636"* ]]'
chk "SP2 the sub-card itself still routes" '[[ $LOG == *"start claude2 638"* ]]'
reset; cards "$(tcard 636 Queued 0 "$W" OPEN "Research parent")" "$(tcard 638 Done 2 "$W" CLOSED "Phase C (part of #636)")"; r
chk "SP3 all sub-cards closed: parent routes again" '[[ $LOG == *"start claude2 636"* ]] && [[ $OUT != *"parent of open"* ]]'
reset; cards "$(tcard 63 Queued 0 "$W" OPEN "Other parent")" "$(tcard 638 Queued 2 "$W" OPEN "Phase C (part of #636)")"; r
chk "SP4 exact match: a sub-card of #636 does not hold #63" '[[ $LOG == *"start claude2 63"* ]] && [[ $OUT != *"#63 skipped"* ]]'
reset; cards "$(tcard 6 Queued 0 "$W" OPEN "Parent")" "$(tcard 9 Now 2 "" OPEN "x (part of #66)")" "$(tcard 8 Queued 3 "$W" OPEN "no title marker #6")"; r
chk "SP5 a longer number or a bare #6 in a title does not hold #6" '[[ $LOG == *"start claude2 6"* ]]'

# #660: admission control, shadow mode: a row per tick, no change to starts
reset; rm -f "$STATE_DIR/router-history.jsonl"; cards "$(card 61 Queued 3 "$W")"; r
chk "AD1 a tick logs one admission-shadow row" '[[ $(grep -c "\"kind\": \"admission-shadow\"" "$STATE_DIR/router-history.jsonl") == 1 ]]'
chk "AD2 shadow mode: the card still starts" '[[ $LOG == *"start claude2 61"* ]]'
reset; rm -f "$STATE_DIR/router-history.jsonl"; ROUTE_MAX_RUNNING=2 r
chk "AD3 pinned ROUTE_MAX_RUNNING=2 is logged as mode 2" 'grep -q "\"mode\": 2" "$STATE_DIR/router-history.jsonl"'
reset; rm -f "$STATE_DIR/router-history.jsonl"; ROUTE_ADMISSION_STATE=/proc/nope/x ROUTE_HISTORY=/proc/nope/h r
chk "AD4 unwritable history: tick still ends normally" '[[ $OUT != *Traceback* ]]'

# #756: an idle worker with no exam pass sits the exam on its own
cat >"$T/bin/exam" <<'XEOF'
#!/bin/bash
echo "exam $EXAM_WORKER $*" >>"$RT/log"
sleep "${EXAM_FAKE_SLEEP:-0}"
exit 0
XEOF
chmod +x "$T/bin/exam"
export ROUTE_EXAM_CMD=$T/bin/exam
ex() { rm -rf "$STATE_DIR/exam-auto"; rm -f "$T/exam/results/results.tsv"
  for w in claude2 claude3 claude4; do
    printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
  printf '{"workers":["claude2","claude5"]}' >/dev/null
  export ROUTE_WORKERS="claude2 claude5 claude6"; }
exr() { ROUTE_EXAM_AUTO=on r "$@"; sleep 0.5; LOG=$(cat "$T/log"); }
exrow() { printf '%s\t231\t%s\tpass=%s\t9s\tx\n' "$1" "$2" "$3" >>"$EXAM/results/results.tsv"; }
hbexam() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["exam_running"])' "$STATE_DIR/router-heartbeat.json"; }
export ROUTE_HEARTBEAT=$STATE_DIR/router-heartbeat.json
now_stamp() { date -d "$1" +%Y%m%d-%H%M%S; }
hbst() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["workers"][sys.argv[2]]["state"])' "$STATE_DIR/router-heartbeat.json" "$1"; }

reset; ex; cards "$(card 5 Queued 3 "$W")"; EXAM_FAKE_SLEEP=3 exr
chk "EX1 no row: exam starts for the first unexamined worker" '[[ $LOG == *"exam claude5 231-aborted-run"* ]] && [[ $OUT == *"claude5: no exam pass; exam 231-aborted-run starts"* ]]'
chk "EX2 only one exam at a time (claude6 waits)" '[ "$(grep -c "^exam " "$T/log")" = 1 ]'
chk "EX3 heartbeat names the running exam" '[ "$(hbexam)" = claude5 ]'
reset; cards "$(card 5 Queued 3 "$W")"; EXAM_FAKE_SLEEP=3 exr
chk "EX4 next tick: no second start while it runs" '[[ $OUT == *"claude5: exam running"* ]] && [[ $LOG != *"exam claude"* ]]'
sleep 3.5
reset; ex; for w in claude5 claude6; do exrow s "$w" yes; done; cards "$(card 5 Queued 3 "$W")"; exr
chk "EX5 pass rows: no exam" '[[ $LOG != *"exam claude"* ]] && [ "$(hbexam)" = "" ]'
reset; ex; exrow "$(now_stamp '1 hour ago')" claude5 no; exrow s claude6 yes; cards "$(card 5 Queued 3 "$W")"; exr
chk "EX6 fail row 1 h old: no retry" '[[ $LOG != *"exam claude"* ]]'
chk "EX7 fail row: one alert, claude5 exam-failed (#924)" '[ "$(grep -c "alert Worker claude5 failed the exam" "$T/sec.log")" = 1 ] && [ "$(hbst claude5)" = exam-failed ]'
exr
chk "EX8 alert is not repeated next tick" '[ "$(grep -c "failed the exam" "$T/sec.log")" = 1 ]'
reset; ex; exrow "$(now_stamp '7 hours ago')" claude5 no; exrow s claude6 yes; cards "$(card 5 Queued 3 "$W")"; exr
chk "EX9 fail row 7 h old: exam retried" '[[ $LOG == *"exam claude5"* ]]'
reset; ex; exrow s claude6 yes; cards "$(card 5 Queued 3 "$W")"; exr --dry-run
chk "EX10 dry run shows the exam, starts nothing" '[[ $OUT == *"claude5: no exam pass; exam 231-aborted-run would start"* ]] && [[ $LOG != *"exam claude"* ]]'
# #924: a failed exam blocks every card; the alert names the reason
reset; ex; exrow "$(now_stamp '1 hour ago')" claude5 no; cards "$(card 5 Queued 3 "$W")"
mkdir -p "$STATE_DIR/exam-auto"; echo claude5 >"$STATE_DIR/exam-auto/who"
echo "Not logged in - Please run /login" >"$STATE_DIR/exam-auto/last.log"; rm -f "$T/sec.log"
ROUTE_WORKERS=claude5 exr
chk "EX11 last exam failed: no start, state exam-failed" '[[ $LOG != *"start claude5"* && $OUT == *"claude5: last exam failed"* ]] && [ "$(hbst claude5)" = exam-failed ]'
chk "EX12 alert names the reason (Not logged in)" 'grep -q "failed the exam: Not logged in" "$T/sec.log"'
reset; ex; exrow "$(now_stamp '1 hour ago')" claude5 no; exrow "$(now_stamp '10 minutes ago')" claude5 yes; cards "$(card 5 Queued 3 "$W")"
ROUTE_WORKERS=claude5 exr
chk "EX13 a later pass row: the card starts" '[[ $LOG == *"start claude5 5"* ]]'
rm -f "$T/sec.log"; ROUTE_EXAM_AUTO=off; export ROUTE_WORKERS=claude2

# #924: a run that ends "Not logged in" marks the worker, card not blamed
LM=$STATE_DIR/LOGIN-MISSING/claude2
lg() { reset; rm -rf "$STATE_DIR/LOGIN-MISSING"; cards "$(card 5 Queued 3 "$W")"; r
  cards "$(card 5 Now 3 "$W")"; printf '{"result":"%s"}' "$1" >"$T/out/5.out"
  rm -rf "$T/proc/45"; : >"$T/log"; rm -f "$T/sec.log"; r; }
lg "Not logged in $(printf '\xc2\xb7') Please run /login"
chk "LG1 marked login-missing, card to Queued, no failure" '[ -e "$LM" ] && [[ $OUT == *"Not logged in -> worker marked"* && $LOG == *"move 5 Queued"* && $LOG == *"is not logged in; card back to Queued"* && $LOG != *"failure 1"* ]] && [ "$(nfail)" = 0 ]'
chk "LG2 one alert names the worker" '[ "$(grep -c "alert Worker claude2 is not logged in" "$T/sec.log")" = 1 ]'
cards "$(card 5 Queued 3 "$W")"; : >"$T/log"; r
chk "LG3 next tick: no start, state login-missing" '[[ $LOG != *start* ]] && [ "$(hbst claude2)" = login-missing ]'
touch -d "1 hour ago" "$LM"; exrow "$(now_stamp '10 minutes ago')" claude2 yes; : >"$T/log"; r
chk "LG4 pass row newer than the mark: cleared, card starts" '[ ! -e "$LM" ] && [[ $LOG == *"start claude2 5"* ]]'
lg "Done. Fixed the Not logged in message"
chk "LG5 the words mid-message: normal failure, no mark" '[ ! -e "$LM" ] && [[ $LOG == *"failure 1"* ]]'
lg "Not logged in"; ex; cards "$(card 5 Queued 3 "$W")"; ROUTE_WORKERS=claude2 exr
chk "LG6 exam auto on: the marked worker sits the exam despite its old pass" '[[ $LOG == *"exam claude2 231-aborted-run"* && $LOG != *"start claude2"* ]]'
sleep 0.5; rm -rf "$STATE_DIR/exam-auto"
lg "Not logged in"; ex; cards "$(card 5 Queued 3 "$W")"; mkdir -p "$STATE_DIR/STOP-ONE"; : >"$STATE_DIR/STOP-ONE/claude2"; : >"$T/log"; ROUTE_WORKERS=claude2 exr
chk "LG7 STOP-ONE + login mark: stopped wins, no exam, no start" '[ -e "$LM" ] && [[ $LOG != *"exam claude2"* && $LOG != *"start claude2"* ]] && [ "$(hbst claude2)" = stopped ]'
rm -rf "$STATE_DIR/STOP-ONE"
sleep 0.5; rm -rf "$STATE_DIR/LOGIN-MISSING" "$STATE_DIR/exam-auto"; ROUTE_EXAM_AUTO=off; export ROUTE_WORKERS=claude2

# #877: hold a Queued card whose plan files overlap a card in Now
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"
printf 'tools/route-start\nwiki/a.md\n' >"$T/files-5"; printf 'tools/route-start\n' >"$T/files-6"; r
chk "O1 overlap with a Now card: held, logged, no start" '[[ $OUT == *"#5 held: file overlap with #6"* ]] && [[ $LOG != *"start claude2 5"* ]]'
printf 'tools/other\n' >"$T/files-5"; rm -f "$T/routes.db"; : >"$T/log"; r
chk "O2 different files: starts" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; printf 'tools/x\n' >"$T/files-6"; r
chk "O3 no paths in the candidate plan: no hold (never starve)" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; printf 'tools/x\n' >"$T/files-5"; r
chk "O4 no paths in the Now plan: no hold" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; echo tools/x >"$T/files-5"; echo tools/x >"$T/files-6"; echo fail >"$T/files-6"; r
chk "O5 lookup fails: no hold" '[[ $LOG == *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 1 "$W")"; echo tools/x >"$T/files-5"; r
chk "O6 no Now card: no lookup, no hold" '[[ $LOG == *"start claude2 5"* ]] && [[ $LOG != *"files --files"* ]]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 1 "$W")" "$(card 7 Now 1 "$W")"; echo tools/x >"$T/files-5"; echo tools/x >"$T/files-6"; echo tools/y >"$T/files-7"
ROUTE_WORKERS="claude2 claude3" r
chk "O7 two overlapping Queued cards, two idle workers: only one starts" '[ "$(grep -c "^start" "$T/log")" = 1 ]'

# #939: the heartbeat verdict of a no-cards worker says why (causes A-H)
whyj() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))["workers"][sys.argv[2]]
print(d["state"], json.dumps(d.get("why"), sort_keys=True))' "$HB" "${1:-claude2}"; }
sub() { printf '{"number":%s,"status":"Queued","prio":1,"pin":false,"state":"OPEN","title":"x (part of #%s)","labels":[%s]}' "$1" "$2" "$W"; }
reset; cards "$(card 5 Now 1 "$W")"; r
chk "NC1 A: nothing queued" '[ "$(whyj)" = "no-cards {\"A\": [0, []]}" ]'
reset; cards "$(card 5 Queued 1 "$MGR")" "$(card 6 Queued 1 "$MGR")" "$(card 7 Queued 1 "$MGR")" "$(card 8 Queued 1 "$MGR")"; r
chk "NC2 B: manager label, count 4, first 3 numbers" '[ "$(whyj)" = "no-cards {\"B\": [4, [5, 6, 7]]}" ]'
reset; cards "$(card 5 Queued 1 "$BL")"; r
chk "NC3 C: blocked" '[ "$(whyj)" = "no-cards {\"C\": [1, [5]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")" "$(printf '{"number":6,"status":"Now","prio":1,"pin":false,"state":"OPEN","title":"x (part of #5)","labels":[%s]}' "$W")"; r
chk "NC4 D: parent of an open sub-card; idle line says so" '[ "$(whyj)" = "no-cards {\"D\": [1, [5]]}" ] && [[ $OUT == *"(Queued: #5 parent of open sub-cards)"* ]]'
reset; echo sudo >"$T/hint-5"; cards "$(card 5 Queued 1 "$W")"; ROUTE_WORKERS=claude5 r
chk "NC5 E: hint, no exam" '[ "$(whyj claude5)" = "no-cards {\"E\": [1, [5]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 6 Now 1 "$W")"; echo tools/x >"$T/files-5"; echo tools/x >"$T/files-6"; r
chk "NC6 F: file overlap" '[ "$(whyj)" = "no-cards {\"F\": [1, [5]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")" "$(card 9 Now 0 "$W,\"P0\"")"; p0 9; r
chk "NC7 G: P0 on, normal card waits (p0-standby)" '[ "$(whyj)" = "p0-standby {\"G\": [1, [5]]}" ]'
reset; cards "$(card 31 Queued 1 "$W")"; echo '[{"state":"OPEN","url":"u/pull/9","fix":""}]' >"$T/prs/31"; r
chk "NC8 H: card freed (adopted PR)" '[ "$(whyj)" = "no-cards {\"H\": [1, [31]]}" ]'
reset; cards "$(card 5 Queued 1 "$W")"; r
chk "NC9 a started worker has no why key" '[ "$(whyj)" = "busy null" ]'

# BR: #993 a browser-check card needs CHECK_MIN_MB + 400 MB on a local host
reset; rm -f "$T"/browser-*; touch "$T/browser-5"; cards "$(card 5 Queued 1 "$W")"; r
chk "BR1 local 1953 MB: browser card assigned, no lookup" '[[ $LOG == *"start claude2 5"* ]] && [[ $LOG != *"browser 5"* ]]'
reset; touch "$T/browser-5"; cards "$(card 5 Queued 1 "$W")" "$(card 6 Queued 2 "$W")"
printf 'MemTotal: 978000 kB\nMemAvailable: 900000 kB\n' >"$T/meminfo"; r
chk "BR2 local 955 MB: browser card held, the other one starts" '[[ $OUT == *"#5 held for claude2: host too small for the browser check (955 MB < 1200)"* ]] && [[ $LOG == *"start claude2 6"* ]] && [[ $LOG != *"start claude2 5"* ]]'
host 1000000 0.50; rm -f "$T"/browser-*

echo "---"; echo "passed $P, failed $F"
[ "$F" = 0 ]
