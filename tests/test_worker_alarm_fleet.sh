#!/bin/bash
# tools/worker-alarm: fleet alarm, router errors, sensitive PRs, roster, show.
# Split from test_worker_alarm.sh (shellcheck cap, #1994).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"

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


finish
