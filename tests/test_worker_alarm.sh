#!/bin/bash
# Offline tests for tools/worker-alarm (#275). Heartbeat,
# routes.db, /proc and worker status are fakes in a temp dir;
# ALARM_NOW fixes the clock. S=path overrides the script
# (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

export STATE_DIR=$T/state ROUTE_DB=$T/routes.db
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws
export ROUTE_ENABLED=1 ROUTE_WORKERS=claude2
export CUTOVER_STATE=$T/cut  # #1957: never the real switch
# never read the tester's real wake env file (#937)
export ALARM_ENV_FILE=$T/no-wake.env
# #1067: open PRs come from a file, never from the real gh
export ALARM_PRS_CMD="cat $T/prs.json"
# #1404: measure-worker-busy output is a fake file, never the real logs
export ALARM_BUSY_CMD="cat $T/busy.json"
: >"$T/busy.json"
echo '[]' >"$T/prs.json"
# #1489: approvals, merged PRs and router ticks are fakes too: never the
# real auto-reviews dir, a real `gh pr list --state merged` or real ticks
export REVIEW_DIR=$T/reviews0 ALARM_MERGED_CMD="echo []" ROUTE_WORKER_TICKS=$T/none
mkdir -p "$REVIEW_DIR"
mkdir -p "$STATE_DIR" "$ROUTE_PROC" "$WORKER_STATUS_DIR"
T0=1000000; NOW=$T0
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }
# hb STATE [CARDS] [AGE_S]: router heartbeat for claude2
hb() {
  printf '{"time": %s, "workers": {"claude2": {"state": "%s", "cards": [%s]}}}' \
    $((NOW-${3:-0})) "$1" "$2" >"$STATE_DIR/router-heartbeat.json"
}
reset() { rm -f "$STATE_DIR"/* "$ROUTE_DB"; rm -rf "${ROUTE_PROC:?}"/*; NOW=$T0; }
# sql STATEMENT...: run on routes.db (router schema)
sql() {
  python3 - "$ROUTE_DB" "$@" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1], isolation_level=None)
c.execute("CREATE TABLE IF NOT EXISTS routes(card INTEGER UNIQUE, worker TEXT,"
          " started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER, miss INTEGER)")
c.execute("CREATE TABLE IF NOT EXISTS fixes(pr TEXT PRIMARY KEY, card INTEGER,"
          " n INTEGER, noted INTEGER, last INTEGER, head TEXT)")
for s in sys.argv[2:]:
    c.execute(s)
PY
}
# mkproc PID START: fake /proc/PID/stat (start time = field 22)
mkproc() {
  mkdir -p "$ROUTE_PROC/$1"
  printf '%s (a) b) S 1 1 1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 %s\n' \
    "$1" "$2" >"$ROUTE_PROC/$1/stat"
}
step() { printf '{"time": %s}' "$1" >"$WORKER_STATUS_DIR/claude2.json"; }

echo "== router dead / quiet cases"
reset; run
chk "A1 no heartbeat: ROUTER DEAD at once" 'has "ROUTER DEAD: no heartbeat"'
reset; hb busy "" 420; run
chk "A2 7 min old: ROUTER DEAD" 'has "last run 7 min ago"'
reset; hb busy "" 300; run
chk "A3 5 min old: quiet" '[ -z "$OUT" ]'
reset; echo '{bad' >"$STATE_DIR/router-heartbeat.json"; run
chk "A4 corrupt heartbeat: ROUTER DEAD" 'has "ROUTER DEAD"'
reset; ROUTE_ENABLED=0 run
chk "A5 router off: check quiet" '[ -z "$OUT" ]'
reset; ROUTE_ENABLED=0 run show
chk "A5b router off: show says ROUTER OFF" 'has "ROUTER OFF"'
EF=$T/wake.env
reset; echo "ROUTE_ENABLED=1" >"$EF"; hb busy "" 0
OUT=$(env -u ROUTE_ENABLED ALARM_ENV_FILE="$EF" ALARM_NOW="$NOW" python3 "$S" show 2>&1)
chk "A5c env file ROUTE_ENABLED=1, none in env: on, quiet" '[ -z "$OUT" ]'
echo "ROUTE_ENABLED=0" >"$EF"
OUT=$(env -u ROUTE_ENABLED ALARM_ENV_FILE="$EF" ALARM_NOW="$NOW" python3 "$S" show 2>&1)
chk "A5d env file ROUTE_ENABLED=0: ROUTER OFF" 'has "ROUTER OFF"'
OUT=$(env -u ROUTE_ENABLED ALARM_ENV_FILE="$T"/none ALARM_NOW="$NOW" python3 "$S" show 2>&1)
chk "A5e no env file, none in env: ROUTER OFF" 'has "ROUTER OFF"'
# #937: the office watchdog runs `show` with no wake env (env -i);
# roster and STATE_DIR must come from the env file, else claude4
# is not in the roster and its NO CARDS first-seen is pruned
reset; R=$T/roster; EF=$T/wake.env
printf 'local claude2 1\nlocal claude4 1\nvps2 claude5 1\n' >"$R"
printf 'ROUTE_ENABLED=1\nROUTE_REMOTE=1\nROUTE_ROSTER=%s\n' "$R" >"$EF"
printf '{"time": %s, "workers": {"claude4": {"state": "no-cards"}, "claude5": {"state": "no-cards"}}}' \
  "$NOW" >"$STATE_DIR/router-heartbeat.json"
printf '{"seen": {"router:nocards": {"first": %s, "shown": 0}}}' \
  $((NOW-200)) >"$STATE_DIR/worker-alarm.json"
# the manager's repro: state and heartbeat paths in env, no roster
wd() { OUT=$(env -i HOME="$T/home" PATH=/usr/bin:/bin ALARM_ENV_FILE="$EF" \
  STATE_DIR="$STATE_DIR" ROUTE_DB="$ROUTE_DB" ALARM_NOW="$NOW" \
  python3 -I "$S" show 2>&1); }
wd
chk "A8 watchdog env -i: claude4 first-seen kept (#937)" \
  'grep -q "\"router:nocards\": {\"first\": $((T0-200))" "$STATE_DIR/worker-alarm.json"'
NOW=$((T0+400)); wd
chk "A8b 400 s later: claude4 NO CARDS (10 min) (#937)" 'has "NO CARDS: no startable card in Queued; free: claude4 (10 min)"'
chk "A8c remote claude5 not alarmed here (check-office) (#937)" '! has claude5'
OUT=$(env -i HOME="$T/home" PATH=/usr/bin:/bin ALARM_ENV_FILE="$EF" \
  STATE_DIR="$STATE_DIR" ROUTE_WORKERS=claude9 ROUTE_REMOTE=0 \
  ALARM_NOW="$NOW" python3 -I "$S" show 2>&1)
chk "A8d process env wins over the file (#937)" '! has claude4'
reset; : >"$STATE_DIR/STOP-ALL"; run
chk "A6 STOP-ALL: quiet" '[ -z "$OUT" ]'
reset; hb limits
sql "INSERT INTO routes VALUES(9,'claude2',$T0,0,'review','17',0,0)" \
    "INSERT INTO fixes VALUES('17',9,2,1,0,'')"
run; NOW=$((T0+3600)); hb limits; run
chk "A7 limits: quiet, even a stuck PR" '[ -z "$OUT" ]'

echo "== all idle with worker-ok cards queued (#614)"
# hbq STATE CARDS: heartbeat with queued_ok list
hbq() { printf '{"time": %s, "workers": {"claude2": {"state": "%s"}}, "queued_ok": [%s]}' \
  "$NOW" "$1" "$2" >"$STATE_DIR/router-heartbeat.json"; }
reset; hbq limits "5,6"; run; NOW=$((T0+540)); hbq limits "5,6"; run
chk "I1 limits + queued, 9 min: quiet" '[ -z "$OUT" ]'
NOW=$((T0+600)); hbq limits "5,6"; run
chk "I2 limits + queued, 10 min: ALL IDLE" 'has "ALL IDLE: 2 startable cards Queued"'
reset; hbq limits ""; run; NOW=$((T0+900)); hbq limits ""; run
chk "I3 limits, nothing queued: quiet" '[ -z "$OUT" ]'
reset; hbq busy "5"; run; NOW=$((T0+900)); hbq busy "5"; run
chk "I4 worker busy: quiet" '[ -z "$OUT" ]'
reset; hbq limits "5"; sql "INSERT INTO routes VALUES(9,'claude2',$T0,0,'running','',0,0)"
run; NOW=$((T0+900)); hbq limits "5"; run
chk "I5 a run is still going (limits since): no ALL IDLE" '! has "ALL IDLE"'
reset; hbq error "5"; run; NOW=$((T0+600)); hbq error "5"; run
chk "I6 any other reason (error): ALL IDLE" 'has "ALL IDLE"'
reset; hbq p0-standby "5"; run; NOW=$((T0+900)); hbq p0-standby "5"; run
chk "I7 p0-standby is on purpose: quiet" '[ -z "$OUT" ]'

echo "== blocked (#927)"
reset; hb exam-failed; run show; NOW=$((T0+900)); hb exam-failed; run
chk "B1 exam-failed: alarm names state and fix" 'has "claude2 EXAM FAILED" && has "run-worker-exam"'
reset; hbq login-missing "5"; run show; NOW=$((T0+900)); hbq login-missing "5"; run
chk "B2 login-missing: alarm names state and fix" 'has "claude2 NOT LOGGED IN" && has "gsu"'
chk "B3 blocked is not ALL IDLE" '! has "ALL IDLE"'

echo "== no cards only with a startable card (#1426)"
hbs() { printf '{"time": %s, "workers": {"claude2": {"state": "no-cards"}}, "queued_ok": [5,6], "startable": [%s]}' \
  "$NOW" "$1" >"$STATE_DIR/router-heartbeat.json"; }
reset; hbs ""; run show; NOW=$((T0+900)); hbs ""; run
chk "NS1 Queued but none startable: no NO CARDS" '! has "NO CARDS"'
reset; hbs "5"; run show; NOW=$((T0+300)); hbs "5"; run
chk "NS2 startable card + free worker: NO CARDS" 'has "router NO CARDS: 1 startable Queued, not started; free: claude2"'
echo "== no cards: threshold, repeat, episode"
reset; hb no-cards; run show; NOW=$((T0+300)); hb no-cards; run
chk "N0 show records first sight (#707): check 5 min on fires" 'has "NO CARDS"'
reset; hb no-cards; run
chk "N1 first sight: quiet (5 min)" '[ -z "$OUT" ]'
NOW=$((T0+240)); hb no-cards; run
chk "N2 4 min: quiet" '[ -z "$OUT" ]'
NOW=$((T0+300)); hb no-cards; run
chk "N3 5 min: NO CARDS" 'has "router NO CARDS: no startable card in Queued; free: claude2 (5 min)"'
chk "N3b logged" 'grep -q "NO CARDS" "$STATE_DIR/worker-alarm.log"'
NOW=$((T0+600)); hb no-cards; run
chk "N4 shown 5 min ago: quiet" '[ -z "$OUT" ]'
run show
chk "N5 show: still listed" 'has "NO CARDS"'
run
chk "N5b show did not set the repeat stamp" '[ -z "$OUT" ]'
NOW=$((T0+2100)); hb no-cards; run
chk "N6 30 min later: repeats" 'has "free: claude2 (35 min)"'
NOW=$((T0+3800)); hb busy; run
chk "N7 busy: quiet" '[ -z "$OUT" ]'
NOW=$((T0+3900)); hb no-cards; run
chk "N8 new episode (repeat was due): quiet" '[ -z "$OUT" ]'

echo "== start fails, cap, stuck PR"
reset; hb start-fails "6,5"; run
NOW=$((T0+840)); hb start-fails "6,5"; run
chk "S1 14 min: quiet" '[ -z "$OUT" ]'
NOW=$((T0+900)); hb start-fails "6,5"; run
chk "S2 15 min: lists cards" 'has "claude2 START FAILS: #6 #5 did not start"'
reset; hb cap; run; NOW=$((T0+900)); hb cap; run
chk "C1 cap 15 min: PR CAP" 'has "claude2 PR CAP"'
reset; hb busy
sql "INSERT INTO routes VALUES(9,'claude2',$T0,0,'review','17',0,0)" \
    "INSERT INTO fixes VALUES('17',9,1,0,0,'')"
run; NOW=$((T0+900)); hb busy; run
chk "P1 one fix run: quiet" '[ -z "$OUT" ]'
sql "UPDATE fixes SET n=2"; run; NOW=$((T0+1800)); hb busy; run
chk "P2a two fix runs, PR fixed since (noted=0): quiet (#684)" '[ -z "$OUT" ]'
sql "UPDATE fixes SET noted=1"; run; NOW=$((T0+2700)); hb busy; run
chk "P2 two fix runs noted, 15 min: STUCK PR" 'has "claude2 STUCK PR: #9 17"'
chk "P3 text says still needs a fix, not failing (#684)" 'has "still needs a fix after 2 fix runs" && ! has "failing"'

echo "== running rows: crashed, hung, long"
reset; hb busy; mkproc 42 777; step $T0
sql "INSERT INTO routes VALUES(9,'claude2',$T0,42,'running',NULL,777,0)"
NOW=$((T0+600)); hb busy; step $NOW; run
chk "R1 alive, fresh step: quiet" '[ -z "$OUT" ]'
NOW=$((T0+1500)); hb busy; run
chk "R2 no step 15 min: HUNG at once" 'has "claude2 HUNG: #9 no new step for 15 min"'
NOW=$((T0+4300)); hb busy; step $NOW; run
chk "R3 71 min: LONG" 'has "claude2 LONG: #9 running 71 min"'
chk "R3b fresh step: not HUNG" '! has HUNG'
reset; hb busy; mkproc 42 778
sql "INSERT INTO routes VALUES(9,'claude2',$T0,42,'running',NULL,777,0)"
run; NOW=$((T0+900)); hb busy; run
chk "R4 pid reused: CRASHED" 'has "claude2 CRASHED: #9"'
reset; hb busy
sql "INSERT INTO routes VALUES(9,'claude2',$T0,42,'running',NULL,777,0)"
run; NOW=$((T0+840)); hb busy; run
chk "R5 gone 14 min: quiet" '[ -z "$OUT" ]'
reset; echo nodb >"$ROUTE_DB"; hb busy; run
chk "R6 bad db: says so" 'has "routes.db unreadable"'

echo "== workers come from ROUTE_WORKERS"
reset
two() {
  printf '{"time": %s, "workers": {"claude2": {"state": "busy"}, "claude3": {"state": "no-cards"}}}' \
    "$NOW" >"$STATE_DIR/router-heartbeat.json"
}
export ROUTE_WORKERS="claude2 claude3"
two; run; NOW=$((T0+300)); two; run
chk "W1 claude3 idle: its line only" 'has "NO CARDS" && has "free: claude3" && ! has claude2'
sql "INSERT INTO routes VALUES(9,'claude9',$T0,0,'running',NULL,0,0)"
NOW=$((T0+1200)); two; run; NOW=$((T0+2200)); two; run show
chk "W2 unknown worker row: ignored" '! has claude9'
export ROUTE_WORKERS=claude2

echo "== ack"
reset; run ack claude2 61
chk "K1 ack 61: refused" '[ $RC = 2 ] && has "1-60"'
run ack claude2 0
chk "K2 ack 0: refused" '[ $RC = 2 ]'
run ack claude2
chk "K3 ack without MIN: refused" '[ $RC = 2 ]'
hb no-cards; run; run ack claude2 10
chk "K4 ack 10: ok, logged" '[ $RC = 0 ] && grep -q "ack claude2 10" "$STATE_DIR/worker-alarm.log"'
NOW=$((T0+300)); hb no-cards; run
chk "K5 acked: quiet" '[ -z "$OUT" ]'
NOW=$((T0+360)); hb no-cards "" 420; run
chk "K6 ack is per worker: router still alarms" 'has "ROUTER DEAD"'
NOW=$((T0+601)); hb no-cards; run
chk "K7 ack expired: alarms again" 'has "NO CARDS"'
echo "== one alarm for the whole fleet (#1064)"
reset; export ROUTE_WORKERS="claude2 claude3 claude4"
three() { printf '{"time": %s, "workers": {"claude2": {"state": "%s"}, "claude3": {"state": "%s"}, "claude4": {"state": "%s"}}}' \
    "$NOW" "$1" "$2" "$3" >"$STATE_DIR/router-heartbeat.json"; }
three no-cards no-cards busy; run; NOW=$((T0+300)); three no-cards no-cards busy; run
chk "F1 two workers: ONE line naming both" '[ "$(grep -c "NO CARDS" <<<"$OUT")" = 1 ] && has "free: claude2, claude3"'
chk "F1b one first-seen key" '[ "$(grep -o "[a-z0-9]*:nocards" "$STATE_DIR/worker-alarm.json" | sort -u)" = "router:nocards" ]'
reset; three no-cards busy busy; run; NOW=$((T0+300)); three no-cards busy busy; run
chk "F2 one worker: same key" 'has "free: claude2 (" && grep -q "router:nocards" "$STATE_DIR/worker-alarm.json"'
NOW=$((T0+310)); three no-cards no-cards busy; run show
chk "F2b second worker joins: same streak, 5 min kept" 'has "free: claude2, claude3 (5 min)"'
reset; three busy busy busy; run; NOW=$((T0+300)); three busy busy busy; run
chk "F3 none: no key" '[ -z "$OUT" ] && ! grep -q nocards "$STATE_DIR/worker-alarm.json"'
reset; three no-cards no-cards busy; run show; run ack claude2 10; NOW=$((T0+300)); three no-cards no-cards busy; run
chk "F4 only one of two acked: still alarms" 'has "NO CARDS"'
run ack claude3 10; run
chk "F5 both acked: quiet" '[ -z "$OUT" ]'
reset; three no-cards no-cards busy; run show; run ack nocards 10; NOW=$((T0+300)); three no-cards no-cards busy; run
chk "F6 ack nocards: quiet" '[ -z "$OUT" ]'
export ROUTE_WORKERS="claude2"

echo "== router errors (#365)"
hbe() { printf '{"time": %s, "workers": {"claude2": {"state": "busy"}}, "errors": ["%s"]}' \
    $((NOW-${2:-0})) "$1" >"$STATE_DIR/router-heartbeat.json"; }
reset; hbe "sweep: KeyError: x"; run
chk "E1 errors just seen: quiet" '[ -z "$OUT" ]'
NOW=$((T0+240)); hbe "sweep: KeyError: x"; run
chk "E2 errors 4 min: ROUTER ERRORS names the step" 'has "ROUTER ERRORS" && has "sweep"'
NOW=$((T0+300)); hb busy; run show
chk "E3 clean heartbeat: alarm gone" '! has "ROUTER ERRORS"'
reset; hbe "sweep: boom" 400; run
chk "E4 stale heartbeat: only ROUTER DEAD" 'has "ROUTER DEAD" && ! has "ROUTER ERRORS"'

echo "== sensitive-word PRs first (#408)"
export ROUTE_OUT=$T/out; mkdir -p "$ROUTE_OUT"
reset; rm -f "$ROUTE_OUT"/*; hb busy
sql "INSERT INTO routes VALUES(3,'claude2',$T0,0,'review','13',0,0)" \
    "INSERT INTO routes VALUES(9,'claude2',$T0,0,'review','19',0,0)" \
    "INSERT INTO fixes VALUES('13',3,2,1,0,'')" "INSERT INTO fixes VALUES('19',9,2,1,0,'')"
run; NOW=$((T0+900)); hb busy; run show
chk "S1 no hint file: card order, no tag" '[ "$(head -1 <<<"$OUT" | grep -c "#3 ")" = 1 ] && ! has "grade first"'
echo "sensitive: sudo" >"$ROUTE_OUT/9.hint"; run show
chk "S2 hint file: #9 listed first and tagged" '[ "$(head -1 <<<"$OUT" | grep -c "#9 ")" = 1 ] && has "#9 19 still needs a fix after 2 fix runs [sensitive: grade first]"'
chk "S3 the other PR is not tagged" '[ "$(grep -c "grade first" <<<"$OUT")" = 1 ]'

echo "== worker list from the router roster (#484)"
printf 'local claude2 1\nlocal claude3 1\nvps2 claude5 2\n' >"$T/roster"
hb3() {
  printf '{"time": %s, "workers": {"claude2": {"state": "no-cards"}, "claude3": {"state": "no-cards"}, "claude5": {"state": "no-cards"}}}' \
    "$NOW" >"$STATE_DIR/router-heartbeat.json"
}
# rr ENV...: first sight at T0, then show 6 min later (episode > 5 min)
rr() { NOW=$T0; hb3; env "$@" ALARM_NOW=$NOW python3 "$S" >/dev/null 2>&1
  NOW=$((T0+400)); hb3; OUT=$(env "$@" ALARM_NOW=$NOW python3 "$S" show 2>&1); }
reset; rr ROUTE_REMOTE=1 ROUTE_ROSTER="$T/roster"
chk "R1 roster 2 local + 1 remote: local two alarmed" 'has "free: claude2, claude3"'
chk "R2 remote row skipped (check-office covers it)" '! has "claude5"'
reset; rr ROUTE_ROSTER="$T/roster"
chk "R3 ROUTE_REMOTE off: ROUTE_WORKERS only" 'has "free: claude2 (" && ! has "claude3" && ! has "claude5"'
printf 'def roster(:\n' >"$T/bad-router"
reset; rr ROUTER_FILE="$T/bad-router" ROUTE_REMOTE=1 ROUTE_ROSTER="$T/roster"
chk "R4 import fails: fallback to ROUTE_WORKERS" 'has "free: claude2 (" && ! has "claude3"'
chk "R5 import fails: log line" 'grep -q "roster not read (SyntaxError)" "$STATE_DIR/worker-alarm.log"'

echo "== show alone keeps first-seen times (#707)"
reset; rm -f "$ROUTE_OUT"/*; hb busy
sql "INSERT INTO routes VALUES(4,'claude2',$T0,0,'review','14',0,0)" \
    "INSERT INTO fixes VALUES('14',4,2,1,0,'')"
run show
chk "K1 show at 0: STUCK PR not yet due" '[ -z "$OUT" ]'
NOW=$((T0+901)); hb busy; run show
chk "K2 show at thr+1: STUCK PR listed" 'has "claude2 STUCK PR: #4 14 still needs a fix after 2 fix runs (15 min)"'
chk "K3 show wrote no log" '[ ! -e "$STATE_DIR/worker-alarm.log" ]'
run
chk "K4 check after show: still prints once" 'has "STUCK PR"'
sql "DELETE FROM routes"; NOW=$((T0+1000)); hb busy; run show
chk "K5 cleared: episode dropped" '! grep -q stuck "$STATE_DIR/worker-alarm.json"'
# a caller holding the lock makes show wait (no stale write-back)
python3 -c 'import fcntl,sys,time
f=open(sys.argv[1],"a"); fcntl.flock(f,fcntl.LOCK_EX)
open(sys.argv[2],"w").close(); time.sleep(2)' \
  "$STATE_DIR/worker-alarm.json.lock" "$T/held" &
LP=$!
for _ in $(seq 50); do [ -e "$T/held" ] && break; sleep 0.1; done
S0=$(date +%s%N); run show; S1=$(date +%s%N); wait "$LP"
chk "K6 lock held by another caller: show waits" '[ $(( (S1-S0)/1000000 )) -ge 1000 ]'
for i in 1 2 3 4 5 6; do ALARM_NOW=$NOW python3 "$S" show >/dev/null 2>&1 & done; wait
chk "K7 6 shows at once: state is valid JSON" 'python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$STATE_DIR/worker-alarm.json"'

echo "== OLD PR (#1067)"
# prs N BRANCH AGE_H: one open PR created AGE_H h before NOW
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
prs() { printf '[{"number":%s,"headRefName":"%s","createdAt":"%s","updatedAt":"%s"}]' \
  "$1" "$2" "$(iso $((NOW-$3*3600)))" "$(iso $((NOW-60)))" >"$T/prs.json"; }
reset; hb busy; prs 813 claude4/1067-x 5; run
chk "O1 created 5 h ago, updated 1 min ago: OLD PR" 'has "OLD PR: #1067 PR 813 open 5 h (limit 4)"'
reset; hb busy; prs 813 claude4/1067-x 3; run
chk "O2 created 3 h ago: none" '! has "OLD PR"'
reset; hb busy; prs 813 main-fix 9; run
chk "O3 not a worker branch: none" '! has "OLD PR"'
reset; hb busy; prs 813 claude4/1067-x 5; run
FIRST=$OUT; NOW=$((T0+3600)); hb busy; prs 813 claude4/1067-x 6; run show
chk "O4 hour later: text changed" '[ "$OUT" != "$FIRST" ] && has "open 6 h"'
cat >"$T/key.py" <<'PY'
import importlib.machinery, os, sys
ld = importlib.machinery.SourceFileLoader("co", sys.argv[1])
m = ld.load_module()
print("\n".join(sorted(m.worker_checks())))
PY
CO=$D/modules/claude/office-watchdog/check-office.py
reset; hb busy; prs 813 claude4/1067-x 5; K1=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
NOW=$((T0+3600)); hb busy; prs 813 claude4/1067-x 6
K2=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
OUT="$K1 | $K2"
chk "O5 two checks 1 h apart: same watchdog key" '[ -n "$K1" ] && grep -q "OLD PR" <<<"$K1" && [ "$K1" = "$K2" ]'
reset; hb busy; ALARM_PRS_CMD=false run
chk "O6 gh fails: quiet" '[ -z "$OUT" ]'
# #1358, #1425: an approved head (.ok) waits in the merge queue: a state, no alarm
export REVIEW_DIR=$T/reviews; mkdir -p "$REVIEW_DIR"
prh() { printf '[{"number":813,"headRefName":"claude4/1067-x","headRefOid":"%s","createdAt":"%s"}]' \
  "$2" "$(iso $((NOW-$1*3600)))" >"$T/prs.json"; }
H1=aaaaaaaaaaaabbbbbbbbbbbbbbbbbbbbbbbbbbbb; H0=cccccccccccc0000000000000000000000000000
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"
reset; hb busy; prh 5 $H1; run
chk "O7 5 h, .ok for head: queue state, no alarm" '[ -z "$OUT" ]'
rm "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"; reset; hb busy; prh 5 $H1; run
chk "O8 5 h, no .ok: OLD PR" 'has "OLD PR: #1067 PR 813 open 5 h (limit 4)"'
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"; reset; hb busy; prh 13 $H1; run
chk "O9 13 h, .ok: escalated as ok-wait (#1535)" 'has "open 13 h (limit 4) reason ok-wait ESCALATE (over 3x limit)"'
reset; hb busy; prh 5 $H0; run
chk "O10 .ok is for an older head: OLD PR" 'has "open 5 h (limit 4)"'
# #1522: .ok for an older head, same patch-id -> backlog; else OLD PR
rm -f "$REVIEW_DIR"/*.ok; touch "$REVIEW_DIR/pr-813-$(echo $H0|cut -c1-12).ok"
printf '#!/bin/sh\nexit 0\n' >"$T/carry-yes"; printf '#!/bin/sh\nexit 1\n' >"$T/carry-no"; chmod +x "$T"/carry-*
reset; hb busy; prh 5 $H1; ALARM_CARRY_CMD="$T/carry-yes" run
chk "O14 old-head .ok, same patch: queue state, no alarm" '[ -z "$OUT" ]'
reset; hb busy; prh 5 $H1; ALARM_CARRY_CMD="$T/carry-no" run
chk "O15 old-head .ok, other patch: OLD PR" 'has "OLD PR: #1067 PR 813"'
reset; hb busy; prh 5 $H1; run
chk "O16 old-head .ok, no git object: fail closed, OLD PR" 'has "OLD PR: #1067 PR 813"'
# #1526: 5 older .ok files; only the newest (by mtime, last by sha) carries
rm -f "$REVIEW_DIR"/*.ok
for s in 111111111111:400 222222222222:300 333333333333:200 444444444444:100; do
  touch -d "@$(( $(date +%s) - ${s#*:} ))" "$REVIEW_DIR/pr-813-${s%:*}.ok"; done
touch -d "@$(( $(date +%s) - 10 ))" "$REVIEW_DIR/pr-813-ffffffffffff.ok"
printf '#!/bin/sh\n[ "$1" = ffffffffffff ]\n' >"$T/carry-newest"; chmod +x "$T/carry-newest"
reset; hb busy; prh 5 $H1; ALARM_CARRY_CMD="$T/carry-newest" run
chk "O17 4+ old .ok, newest carries: no alarm" '[ -z "$OUT" ]'
rm -f "$REVIEW_DIR"/*.ok; touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"
reset; hb busy; prh 5 $H1; K1=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
NOW=$((T0+3600)); hb busy; prh 6 $H1
K2=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
chk "O11 (no alarm while queued): empty key both times" '[ -z "$K1" ] && [ -z "$K2" ]'
# two approved + one unapproved: only the unapproved one alarms
touch "$REVIEW_DIR/pr-1-dddddddddddd.ok" "$REVIEW_DIR/pr-2-eeeeeeeeeeee.ok"
reset; hb busy
printf '[{"number":1,"headRefName":"claude4/1-x","headRefOid":"%s","createdAt":"%s"},{"number":2,"headRefName":"claude4/2-x","headRefOid":"%s","createdAt":"%s"},{"number":3,"headRefName":"claude4/3-x","headRefOid":"%s","createdAt":"%s"}]' \
  dddddddddddd0 "$(iso $((NOW-6*3600)))" eeeeeeeeeeee0 "$(iso $((NOW-9*3600)))" ffffffffffff0 "$(iso $((NOW-5*3600)))" >"$T/prs.json"
run
chk "O12 2 approved + 1 not: one OLD PR only" '[ "$(grep -c . <<<"$OUT")" = 1 ] && has "OLD PR: #3 PR 3 open 5 h"'
reset; hb busy; prh 3 $H1; run
chk "O13 approved but under 4 h: quiet" '[ -z "$OUT" ]'
# #1535: one reason per OLD PR line; ESCALATE over 3 x the limit
# prx AGE_H EXTRA_JSON: PR 813 on head H1 with extra fields
prx() { printf '[{"number":813,"headRefName":"claude4/1067-x","headRefOid":"%s","createdAt":"%s"%s}]' \
  "$H1" "$(iso $((NOW-$1*3600)))" "$2" >"$T/prs.json"; }
RED=',"statusCheckRollup":[{"status":"COMPLETED","conclusion":"FAILURE"}]'
RUN=',"statusCheckRollup":[{"status":"IN_PROGRESS","conclusion":""}]'
rm -f "$REVIEW_DIR"/*.ok
reset; hb busy; prx 5 ""; run
chk "R1 no .ok at all: reason no-ok" 'has "(limit 4) reason no-ok" && ! has ESCALATE'
touch "$REVIEW_DIR/pr-813-$(echo $H0|cut -c1-12).ok"
reset; hb busy; prx 5 ""; ALARM_CARRY_CMD="$T/carry-no" run
chk "R2 .ok on an older head: reason moved" 'has "reason moved"'
reset; hb busy; prx 5 "$RED"; ALARM_CARRY_CMD="$T/carry-no" run
chk "R3 a check failed: reason ci-red" 'has "reason ci-red"'
reset; hb busy; prx 5 "$RUN"; ALARM_CARRY_CMD="$T/carry-no" run
chk "R4 a check still running: not ci-red (moved)" 'has "reason moved"'
reset; hb busy; prx 5 "$RED"',"mergeable":"CONFLICTING"'; run
chk "R5 conflict + red: reason dirty first" 'has "reason dirty"'
rm -f "$REVIEW_DIR"/*.ok
reset; hb busy; prx 12 ""; run
chk "R6 exactly 12 h (3x): no ESCALATE yet" 'has "open 12 h" && ! has ESCALATE'
reset; hb busy; prx 13 ""; run
chk "R7 13 h unapproved: no-ok ESCALATE" 'has "open 13 h (limit 4) reason no-ok ESCALATE (over 3x limit)"'
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"
reset; hb busy; prx 11 ""; run
chk "R8 approved 11 h: still quiet (#1425)" '[ -z "$OUT" ]'
reset; hb busy; ALARM_OLDPR_HOURS=2 prx 7 ""; ALARM_OLDPR_HOURS=2 run
chk "R9 limit 2 h, approved 7 h: ok-wait ESCALATE" 'has "open 7 h (limit 2) reason ok-wait ESCALATE"'
rm -f "$REVIEW_DIR"/*
export REVIEW_DIR=$T/reviews0

echo "== OLD PR cwd and stale cache (#1283)"
# stub gh: fails unless its cwd is a git repo, like real gh
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<'GH'
#!/bin/bash
git rev-parse --git-dir >/dev/null 2>&1 || { echo "not a git repository" >&2; exit 1; }
cat "$GH_JSON"
GH
chmod +x "$T/bin/gh"
export GH_JSON=$T/prs.json
nogh() { OUT=$(cd "$T" && env -u ALARM_PRS_CMD -u PUBLIC_REPO PATH="$T/bin:$PATH" ALARM_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
reset; hb busy; prs 813 claude4/1067-x 5; nogh show
chk "C1 caller cwd outside the repo still lists PRs" 'has "OLD PR: #1067 PR 813"'
# gh now fails (bad JSON file path); cache written at NOW
GH_JSON=/nonexistent
NOW=$((T0+600)); hb busy; nogh show
chk "C2 gh fails, cache 10 min old: cached PR still shown" 'has "OLD PR: #1067" && ! has "check failing"'
NOW=$((T0+1000)); hb busy; nogh show
chk "C3 gh fails, cache over 3 x TTL: check-failing alarm only" 'has "OLD PR check failing: gh error (cache 16 min old)" && ! has "PR 813"'
unset GH_JSON; export GH_JSON=$T/prs.json

echo "== host busy (#1403)"
echo "[]" >"$T/prs.json"
printf 'USER %%CPU ELAPSED COMMAND\nburn 99.0 05:00 stress\nroot 40.5 1-02:00:00 python3\nw2 10.0 00:10 node\nx 1.0 00:01 other\n' >"$T/ps.txt"
export ALARM_PS_CMD="cat $T/ps.txt"
echo "9.40 8.00 6.00 1/200 99" >"$T/loadavg"; export ROUTE_LOADAVG=$T/loadavg
reset; hb host-busy; run; NOW=$((T0+540)); hb host-busy; run
chk "H1 host-busy 9 min: quiet" '[ -z "$OUT" ]'
NOW=$((T0+660)); hb host-busy; run
chk "H2 11 min: one HOST-BUSY line with age and load" '[ "$(grep -c HOST-BUSY <<<"$OUT")" = 1 ] && has "HOST-BUSY claude2 11m load 9.4"'
chk "H3 names top 3 CPU users, not the 4th" 'has "burn 99.0% stress 05:00" && has "root 40.5% python3" && has "w2 10.0% node" && ! has "other"'
NOW=$((T0+700)); hb host-busy; run
chk "H4 repeat within REPEAT_MIN: quiet" '[ -z "$OUT" ]'
NOW=$((T0+700+1800)); hb host-busy; run
chk "H5 after REPEAT_MIN: again" 'has "HOST-BUSY claude2 41m"'
NOW=$((T0+700+1900)); hb busy; run; run show
chk "H6 state clears: line clears" '[ -z "$OUT" ]'
NOW=$((T0+7000)); hb host-busy; run; NOW=$((T0+7300)); hb host-busy; run
chk "H7 new episode restarts the clock: 5 min quiet" '[ -z "$OUT" ]'
run ack claude2 30; NOW=$((T0+7700)); hb host-busy; run
chk "H8 ack snoozes it" '[ -z "$OUT" ]'
reset; hbq host-busy "5"; run; NOW=$((T0+660)); hbq host-busy "5"; run
chk "H9 ALL IDLE too: one merged line, no double alarm" '[ "$(wc -l <<<"$OUT")" = 1 ] && has "ALL IDLE: 1 startable" && has "HOST-BUSY claude2 11m load 9.4" && has "burn"'
reset; hb host-busy "" 600; run
chk "H10 stale heartbeat: only ROUTER DEAD" 'has "ROUTER DEAD" && ! has "HOST-BUSY"'

echo "== LOW-BUSY (#1404)"
# lb QOK: heartbeat, claude2 busy-state, QOK = queued_ok list
lb() { printf '{"time": %s, "queued_ok": [%s], "workers": {"claude2": {"state": "busy", "cards": []}}}' \
  "$NOW" "$1" >"$STATE_DIR/router-heartbeat.json"; }
busy() { printf '[{"worker":"claude2","host":"local","busy":%s,"causes":[["waiting-ci",50],["idle",90],["fix",10]]}]' "$1" >"$T/busy.json"; }
rm -f "$STATE_DIR"/worker-alarm.json.busy
reset; busy 49; lb 7; run show   # queue seen first now: not yet 3 h
chk "L0 queued under 3 h: no line" '! has LOW-BUSY'
NOW=$((T0+11000)); lb 7; run show
chk "L1 49% queued 3 h: line with top 2 causes" 'has "LOW-BUSY claude2 49% 3h (idle 90m, waiting-ci 50m)"'
chk "L2 only the top 2 causes" '! has "fix 10m"'
NOW=$((T0+11100)); lb 7; run
chk "L3 check prints it too and exits 1 (#1489)" 'has "LOW-BUSY claude2 49%" && [ $RC = 1 ]'
grep -c "LOW-BUSY claude2 49% 3h (idle 90m, waiting-ci 50m)$" "$STATE_DIR/worker-alarm.log" | grep -qx 1 && ok "L4 one log line per 6 h" || no "L4 one log line per 6 h"
reset; busy 79; lb 7; run show; NOW=$((T0+11000)); lb 7; run show
chk "L5a 79%: fires (limit 80, was 50)" 'has "LOW-BUSY claude2 79%"'
reset; busy 81; lb 7; run show; NOW=$((T0+11000)); lb 7; run show
chk "L5 81%: none" '! has LOW-BUSY'
reset; busy 80; lb 7; run show; NOW=$((T0+11000)); lb 7; run show
chk "L5b exactly 80%: none (under 80 only)" '! has LOW-BUSY'
reset; busy 49; lb ""; run show; NOW=$((T0+11000)); lb ""; run show
chk "L6 cards not queued: none" '! has LOW-BUSY'
reset; busy 49; lb 7; run show; NOW=$((T0+5000)); lb ""; run show; NOW=$((T0+11000)); lb 7; run show
chk "L7 queue emptied in the window: none" '! has LOW-BUSY'
# #1409: the empty queue is seen by a `check` run (not `show`), or while the router is stale/off
reset; busy 49; lb 7; run show; NOW=$((T0+5000)); lb ""; run; NOW=$((T0+11000)); lb 7; run show
chk "L7b queue emptied at a check run between two show runs: none (#1409)" '! has LOW-BUSY'
reset; busy 49; lb 7; run show; NOW=$((T0+5000)); lb 7; ROUTE_ENABLED=0 run; NOW=$((T0+11000)); lb 7; run show
chk "L7c router off between two show runs: stamp cleared, none (#1409)" '! has LOW-BUSY'
# unreadable: never LOW-BUSY, two reads in a row -> one UNREADABLE line
reset; printf '[{"worker":"claude2","host":"h1","unreadable":true}]' >"$T/busy.json"
lb 7; run show
chk "L8 unreadable once: no line" '! has UNREADABLE && ! has LOW-BUSY'
NOW=$((T0+400)); lb 7; run show
chk "L9 unreadable twice: one UNREADABLE h1 line" 'has "UNREADABLE h1" && [ "$(grep -c UNREADABLE <<<"$OUT")" = 1 ] && ! has LOW-BUSY'
# merged with ALL IDLE
reset; rm -f "$STATE_DIR"/*.busy; busy 30
printf '{"time": %s, "queued_ok": [7], "workers": {"claude2": {"state": "idle", "cards": []}}}' "$NOW" >"$STATE_DIR/router-heartbeat.json"; run show
NOW=$((T0+11000)); printf '{"time": %s, "queued_ok": [7], "workers": {"claude2": {"state": "idle", "cards": []}}}' "$NOW" >"$STATE_DIR/router-heartbeat.json"; run show
chk "L10 with ALL IDLE: one line" 'has "ALL IDLE" && has "LOW-BUSY claude2 30%" && [ "$(grep -c "LOW-BUSY\|ALL IDLE" <<<"$OUT")" = 1 ]'
# #1521: a shared fleet-wide top cause -> one fleet line
export ROUTE_WORKERS="claude2 claude4 claude5"
lbn() { printf '{"time": %s, "queued_ok": [7], "workers": {"claude2": {"state": "busy", "cards": []}, "claude4": {"state": "busy", "cards": []}, "claude5": {"state": "busy", "cards": []}}}' "$NOW" >"$STATE_DIR/router-heartbeat.json"; }
lbfleet() { printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/B,C",100],["idle",5]]},{"worker":"claude4","busy":30,"causes":[["p0-standby/B,C",110]]},{"worker":"claude5","busy":20,"causes":{"%s":120,"idle":3}}]' "$1" >"$T/busy.json"; }
reset; rm -f "$STATE_DIR"/*.busy; lbfleet "p0-standby/D"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L11 3 workers p0-standby: 1 fleet line" 'has "LOW-BUSY fleet: claude2,claude4,claude5 p0-standby 330m" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/B",100]]},{"worker":"claude4","busy":30,"causes":[["host-busy",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L12 1 p0-standby + 1 host-busy: 2 lines" 'has "LOW-BUSY claude2 40%" && has "LOW-BUSY claude4 30%" && ! has "fleet" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 2 ]'
reset; rm -f "$STATE_DIR"/*.busy; lbfleet "host-busy"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L13 2 fleet + 1 host-busy: fleet line + own line" 'has "LOW-BUSY fleet: claude2,claude4 p0-standby 210m" && has "LOW-BUSY claude5 20%" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 2 ]'
reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["merge-backlog/p0-standby",100]]},{"worker":"claude4","busy":30,"causes":[["merge-backlog/no-cards",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L14 #1538 merge-backlog fleet line names the fix" 'has "LOW-BUSY fleet: claude2,claude4 merge-backlog 210m: workable cards wait on an open PR, fix MERGE BACKLOG first" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
# #1573: a worker busy at every tick of the last 15 min drops out
wt() { python3 -c 'import json,sys
p,w,a,b,st=sys.argv[1:6]
with open(p,"a") as f:
    for t in range(int(a),int(b)+1,60): f.write(json.dumps({"t":t,"w":w,"state":st,"why":"","queued_ok":3})+"\n")' "$ROUTE_WORKER_TICKS" "$@"; }
rb() { export ROUTE_WORKER_TICKS=$T/rticks.jsonl; rm -f "$ROUTE_WORKER_TICKS"; reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/B",100]]},{"worker":"claude4","busy":30,"causes":[["p0-standby/C",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; }
rb; wt claude2 $((NOW-1200)) $((NOW-60)) busy; wt claude4 $((NOW-1200)) $((NOW-60)) busy; run show
chk "RB1 both busy 20 min: no LOW-BUSY line, still logged" '! has LOW-BUSY && grep -q "LOW-BUSY fleet: claude2,claude4" "$STATE_DIR/worker-alarm.log"'
rb; wt claude2 $((NOW-1200)) $((NOW-60)) busy; wt claude4 $((NOW-1200)) $((NOW-360)) busy; wt claude4 $((NOW-300)) $((NOW-300)) idle; wt claude4 $((NOW-240)) $((NOW-60)) busy; run show
chk "RB2 claude4 idle 5 min ago: own line only" 'has "LOW-BUSY claude4 30%" && ! has fleet && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
rb; wt claude2 $((NOW-1200)) $((NOW-660)) idle; wt claude4 $((NOW-1200)) $((NOW-660)) idle; wt claude2 $((NOW-600)) $((NOW-60)) busy; wt claude4 $((NOW-600)) $((NOW-60)) busy; run show
chk "RB3 both busy only 10 min: fleet line stays" 'has "LOW-BUSY fleet: claude2,claude4 p0-standby 210m"'
rb; wt claude2 $((NOW-1200)) $((NOW-60)) busy; wt claude4 $((NOW-1200)) $((NOW-60)) busy; ALARM_LOWBUSY_RECOVER_MIN=0 run show
chk "RB4 RECOVER_MIN=0: old behaviour, fleet line" 'has "LOW-BUSY fleet: claude2,claude4"'
export ROUTE_WORKER_TICKS=$T/none
reset; rm -f "$STATE_DIR"/*.busy; printf '[{"worker":"claude2","busy":40,"causes":[["p0-standby/in-review",100]]},{"worker":"claude4","busy":30,"causes":[["p0-standby/in-review",110]]}]' >"$T/busy.json"; lbn; run show; NOW=$((T0+11000)); lbn; run show
chk "L15 #1572 in-review fleet line: waits on merges" 'has "LOW-BUSY fleet: claude2,claude4 p0-standby/in-review 210m: P0 work waits on merges" && [ "$(grep -c LOW-BUSY <<<"$OUT")" = 1 ]'
export ROUTE_WORKERS=claude2
: >"$T/busy.json"; rm -f "$STATE_DIR"/*.busy

# --- flow alarms (#1489): LOW-SUPPLY, SLOW-DISPATCH, MERGE BACKLOG p95 ---
export ROUTE_WORKER_TICKS=$T/ticks.jsonl ALARM_MERGED_CMD="cat $T/merged.json" REVIEW_DIR=$T/rev
mkdir -p "$REVIEW_DIR"
# ticks FIRST LAST STEP STATE QUEUED [WHY]: one tick row per STEP s for claude2
ticks() {
  python3 - "$ROUTE_WORKER_TICKS" "$@" <<'PY'
import json, sys
p, a, b, step, st, q = sys.argv[1:7]
why = sys.argv[7] if len(sys.argv) > 7 else ""
with open(p, "a") as f:
    for t in range(int(a), int(b) + 1, int(step)):
        f.write(json.dumps({"t": t, "w": "claude2", "state": st, "why": why, "queued_ok": int(q)}) + "\n")
PY
}
fl() { rm -f "$ROUTE_WORKER_TICKS" "$STATE_DIR"/worker-alarm.json* ; reset; echo '[]' >"$T/merged.json"; echo '[]' >"$T/prs.json"; rm -f "$REVIEW_DIR"/*; }
fhb() { hb no-cards "" ; }
echo "== LOW-SUPPLY (#1489)"
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 no-cards 1 "no-card,held"; run
chk "S1 1 startable < 1 free + 2 for 10 min: fires, names cause, check rc 1" 'has "LOW-SUPPLY: 1 startable cards for 1 free" && has "causes: no-card,held" && [ $RC = 1 ]'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 no-cards 2 x; run
chk "S1b 2 startable < 1 free + 2: fires (boundary)" 'has "LOW-SUPPLY: 2 startable"'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 no-cards 3 x; run
chk "S2 3 startable >= 1 + 2: quiet, rc 0" '! has LOW-SUPPLY && [ $RC = 0 ]'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-360)) 120 no-cards 1 x; ticks $((NOW-240)) $((NOW-60)) 120 no-cards 5 x; run
chk "S3 supply back in the window: quiet" '! has LOW-SUPPLY'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 busy 0; run
chk "S4 worker busy (not free): quiet" '! has LOW-SUPPLY'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-240)) $((NOW-60)) 120 no-cards 0 x; run
chk "S5 only 4 min of ticks: quiet" '! has LOW-SUPPLY'
echo "== SLOW-DISPATCH (#1489)"
# three waits: free with 2 cards queued, then busy after WAIT s
slow() { # WAIT
  ticks $((NOW-3000)) $((NOW-3000)) 1 idle 2; ticks $((NOW-3000+$1)) $((NOW-3000+$1)) 1 busy 2
  ticks $((NOW-2000)) $((NOW-2000)) 1 idle 2; ticks $((NOW-2000+$1)) $((NOW-2000+$1)) 1 busy 2
  ticks $((NOW-1000)) $((NOW-1000)) 1 idle 2; ticks $((NOW-1000+$1)) $((NOW-1000+$1)) 1 busy 2; }
fl; NOW=$((T0+5000)); fhb; slow 360; run
chk "D1 p95 360 s: fires, check rc 1" 'has "SLOW-DISPATCH: free worker -> next card p95 360 s over 3 starts" && has "worst claude2 360 s" && [ $RC = 1 ]'
fl; NOW=$((T0+5000)); fhb; slow 60; run
chk "D2 p95 60 s: quiet" '! has SLOW-DISPATCH && [ $RC = 0 ]'
fl; NOW=$((T0+5000)); fhb; slow 120; run
chk "D3 exactly 120 s: quiet (over 2 min only)" '! has SLOW-DISPATCH'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-3000)) $((NOW-2400)) 600 idle 0; ticks $((NOW-2000)) $((NOW-1000)) 500 idle 0; run
chk "D4 free but no card queued: no wait, quiet" '! has SLOW-DISPATCH'
# #1627: the admission gate's hold time is not a dispatch delay
export ROUTE_HISTORY=$T/history.jsonl
gate() { # FIRST LAST STEP ALLOW REASON: admission-shadow rows
  python3 - "$ROUTE_HISTORY" "$@" <<'PY'
import json, sys
p, a, b, step, allow, why = sys.argv[1:7]
with open(p, "a") as f:
    for t in range(int(a), int(b) + 1, int(step)):
        f.write(json.dumps({"kind": "admission-shadow", "time": t, "allow": allow == "yes", "reason": why}) + "\n")
PY
}
fl; rm -f "$ROUTE_HISTORY"; NOW=$((T0+5000)); fhb; slow 300
for b in 3000 2000 1000; do gate $((NOW-b)) $((NOW-b+300)) 30 no "settle: 100s since last start"; done; run
chk "D5 #1627 300 s of settle hold per wait: quiet" '! has SLOW-DISPATCH'
fl; rm -f "$ROUTE_HISTORY"; NOW=$((T0+5000)); fhb; slow 300
for b in 3000 2000 1000; do gate $((NOW-b)) $((NOW-b+300)) 30 yes ok; done; run
chk "D6 #1627 300 s free, startable card, gate allows: fires" 'has "SLOW-DISPATCH: free worker -> next card p95 300 s"  && ! has "mostly gate"'
fl; rm -f "$ROUTE_HISTORY"; NOW=$((T0+5000)); fhb; slow 700
for b in 3000 2000 1000; do gate $((NOW-b)) $((NOW-b+420)) 30 no "cpu: psi some avg300 30 >= 20"; gate $((NOW-b+450)) $((NOW-b+450)) 30 yes ok; done; run
chk "D7 #1627 700 s wait, 450 s gate cpu: fires on the 250 s rest, names gate" 'has "p95 250 s" && has "mostly gate: cpu"'
rm -f "$ROUTE_HISTORY"; unset ROUTE_HISTORY
echo "== queue waits are a state, faults alarm (#1425)"
okfile() { : >"$REVIEW_DIR/pr-$1-$2.ok"; touch -d "@$3" "$REVIEW_DIR/pr-$1-$2.ok"; }
# prq N SECS_AGO ROLLUP: open approved worker PR, created 6 h ago
prq() { printf '{"number":%s,"createdAt":"%s","headRefName":"claude2/%s-x","headRefOid":"%s0","statusCheckRollup":%s}' \
  "$1" "$(iso $((NOW-6*3600)))" "$1" "$2" "${3:-[]}"; }
GREEN='[{"__typename":"CheckRun","status":"COMPLETED","conclusion":"SUCCESS"}]'
RUN='[{"__typename":"CheckRun","status":"IN_PROGRESS","conclusion":""}]'
fl; NOW=$((T0+30000)); fhb
for n in 21 22 23; do okfile $n aaaaaaaaaaa$((n-20)) $((NOW-5*3600)); done
echo "[$(prq 21 aaaaaaaaaaa1 "$GREEN"),$(prq 22 aaaaaaaaaaa2 "$GREEN"),$(prq 23 aaaaaaaaaaa3 "$GREEN")]" >"$T/prs.json"
echo "[{\"mergedAt\":\"$(iso $((NOW-600)))\",\"number\":20}]" >"$T/merged.json"; run
chk "M1 real shape: 3 approved PRs 5 h in queue, merge 10 min ago: zero alarms" '[ -z "$OUT" ] && [ $RC = 0 ]'
fl; NOW=$((T0+30000)); fhb
okfile 21 aaaaaaaaaaa1 $((NOW-7200)); okfile 22 aaaaaaaaaaa2 $((NOW-3600))
echo "[$(prq 21 aaaaaaaaaaa1 "$GREEN"),$(prq 22 aaaaaaaaaaa2 "$GREEN")]" >"$T/prs.json"; run
chk "M2 head approved 2 h, CI green, no merge: one MERGE STALLED for the head, rc 1" '[ "$(grep -c . <<<"$OUT")" = 1 ] && has "MERGE STALLED: PR 21 approved, CI green, no merge for 2 h" && [ $RC = 1 ]'
fl; NOW=$((T0+30000)); fhb
okfile 21 aaaaaaaaaaa1 $((NOW-7200)); echo "[$(prq 21 aaaaaaaaaaa1 "$RUN")]" >"$T/prs.json"; run
chk "M3 same but CI still running: waiting-ci state, quiet" '[ -z "$OUT" ]'
fl; NOW=$((T0+30000)); fhb
okfile 21 aaaaaaaaaaa1 $((NOW-7200)); echo "[$(prq 21 aaaaaaaaaaa1 "$GREEN")]" >"$T/prs.json"
echo "[{\"mergedAt\":\"$(iso $((NOW-1200)))\",\"number\":20}]" >"$T/merged.json"; run
chk "M4 head waits 2 h but a PR merged 20 min ago: queue moves, quiet" '[ -z "$OUT" ]'
fl; NOW=$((T0+30000)); fhb
echo "[$(prq 24 bbbbbbbbbbb1 "$GREEN")]" >"$T/prs.json"; run
chk "M5 unreviewed 6 h PR: exactly one OLD PR line" '[ "$(grep -c . <<<"$OUT")" = 1 ] && has "OLD PR: #24 PR 24 open 6 h"'

echo "== false idle cases (#1668, #1420)"
# 1. router lock held by another run: a skip row, not an idle worker
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 error 0 lock-held; run
chk "F1 lock-held ticks for 10 min: no LOW-SUPPLY" '! has LOW-SUPPLY'
fl; NOW=$((T0+5000)); fhb
ticks $((NOW-3000)) $((NOW-3000)) 1 idle 2; ticks $((NOW-2900)) $((NOW-2400)) 100 error 0 lock-held
ticks $((NOW-2300)) $((NOW-2300)) 1 busy 2
ticks $((NOW-2000)) $((NOW-2000)) 1 idle 2; ticks $((NOW-1900)) $((NOW-1900)) 1 busy 2
ticks $((NOW-1000)) $((NOW-1000)) 1 idle 2; ticks $((NOW-900)) $((NOW-900)) 1 busy 2; run
chk "F2 start delayed by a held lock: not SLOW-DISPATCH" '! has SLOW-DISPATCH'
# 2. between two cards, inside the 180 s settle gate, no gate rows
fl; NOW=$((T0+5000)); fhb; slow 170; run
chk "F3 free 170 s (settle is 180 s): quiet" '! has SLOW-DISPATCH'
# 3. a card in Verify: its PR is merged, the row is review, no card queued
fl; NOW=$((T0+5000)); hb no-cards ""; sql "INSERT INTO routes VALUES(7,'claude2',$((NOW-7200)),0,'review','7',0,0)"
run; NOW=$((NOW+1800)); hb no-cards ""; run
chk "F4 only a Verify card, nothing queued: no STUCK/CRASHED/HUNG" '! has STUCK && ! has CRASHED && ! has HUNG'

# #1957: builds cut over: stale router files are not a dead router
reset; hb idle "" 3600; sql "INSERT INTO routes VALUES(9,'claude2',$((NOW-3000)),4242,'running','',1,0)"
run
chk "C1 builds old, stale heartbeat: ROUTER DEAD" 'has "ROUTER DEAD"'
reset; hb idle "" 3600; sql "INSERT INTO routes VALUES(9,'claude2',$((NOW-3000)),4242,'running','',1,0)"
mkdir -p "$CUTOVER_STATE/cutover"; echo new >"$CUTOVER_STATE/cutover/builds"
run
chk "C2 builds new, stale heartbeat + dead row: no router alarm" '! has "ROUTER DEAD" && ! has CRASHED && ! has HUNG'
rm -rf "$CUTOVER_STATE"

run bogus
chk "X1 unknown mode: usage, rc 2" '[ $RC = 2 ] && has "Usage"'

echo "passed $P, failed $F"
[ "$F" = 0 ]
