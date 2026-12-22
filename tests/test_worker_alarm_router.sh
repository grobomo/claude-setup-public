#!/bin/bash
# tools/worker-alarm: router dead, idle, no cards, start fails, running rows, ack.
# Split from test_worker_alarm.sh (shellcheck cap, #1994).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"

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
wd() { OUT=$(env -i HOME="$T/home" PATH=/usr/bin:/bin ALARM_ENV_FILE="$EF" PAIN_CMD="$PAIN_CMD" PAIN_CMD="$PAIN_CMD" \
  STATE_DIR="$STATE_DIR" ROUTE_DB="$ROUTE_DB" ALARM_NOW="$NOW" \
  python3 -I "$S" show 2>&1); }
wd
chk "A8 watchdog env -i: claude4 first-seen kept (#937)" \
  'grep -q "\"router:nocards\": {\"first\": $((T0-200))" "$STATE_DIR/worker-alarm.json"'
NOW=$((T0+400)); wd
chk "A8b 400 s later: claude4 NO CARDS (10 min) (#937)" 'has "NO CARDS: no startable card in Queued; free: claude4 (10 min)"'
chk "A8c remote claude5 not alarmed here (check-office) (#937)" '! has claude5'
OUT=$(env -i HOME="$T/home" PATH=/usr/bin:/bin ALARM_ENV_FILE="$EF" PAIN_CMD="$PAIN_CMD" PAIN_CMD="$PAIN_CMD" \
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

finish
