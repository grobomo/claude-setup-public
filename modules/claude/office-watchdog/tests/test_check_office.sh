#!/bin/bash
# Offline tests for check-office.py (#332). All files are fakes in
# a temp dir; WATCHDOG_NOW fixes the clock. S=path overrides the
# script (mutation checks).
# shellcheck disable=SC2016,SC2034  # eval strings; RC read in them
D=$(cd "$(dirname "$0")/../../../.." && pwd)
S=${S:-"$D/modules/claude/office-watchdog/check-office.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

export STATE_DIR=$T/state CLAUDE_LOCK=$T/lock TRANSCRIPT_DIR=$T/tr
export WATCHDOG_STATUS=$T/state/status/claude.json
NOW=$(date +%s)
alarm() { printf '#!/bin/sh\n%s\n' "$1" >"$T/alarm"; chmod +x "$T/alarm"; }
export WORKER_ALARM_CMD=$T/alarm
export CUTOVER_STATE=$T/cut  # #1957: never the real switch
# never the real secretary, even if a test turns escalation on
export SECRETARY_CMD=$T/fakesec REPO=o/board
reset() {
  rm -rf "$STATE_DIR" "$TR" "$T/tr"; mkdir -p "$STATE_DIR/status" "$T/tr"
  alarm 'exit 0'
  : >"$STATE_DIR/claude-work.log"
  # a live manager: hold the lock in the background. Keep a live
  # holder across resets; a new one is polled until it holds the
  # lock (no fixed sleep: 80 resets x 0.2 s was half the run, #1407)
  if [ -n "$HOLD" ] && kill -0 "$HOLD" 2>/dev/null; then return; fi
  flock "$CLAUDE_LOCK" sleep 600 & HOLD=$!
  # bounded (#1409): fail after ~5 s (500 x 0.01 s) if the holder never locks
  local i=0
  while flock -n "$CLAUDE_LOCK" true; do
    sleep 0.01; i=$((i+1))
    [ "$i" -lt 500 ] || { echo "reset: lock holder never took $CLAUDE_LOCK" >&2; exit 1; }
  done
}
# the lock holder is flock + a sleep child: kill both
unhold() { [ -n "$HOLD" ] && { pkill -P "$HOLD"; kill "$HOLD"; wait "$HOLD"; } 2>/dev/null; HOLD=; }
run() { OUT=$(WATCHDOG_NOW=$NOW python3 "$S" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }
stamp() { date -d "@$1" '+%F %T'; }   # local time, like the scripts
status() { printf '{"name":"claude","time":%s}' "$1" >"$WATCHDOG_STATUS"; }
trap 'unhold; rm -rf "$T"' EXIT

reset; run
chk "healthy office: no problems" 'has "0 problem(s)" && [ $RC = 0 ]'
chk "writes watchdog.json" 'grep -q "\"problems\": {}" "$STATE_DIR/watchdog.json"'

unhold; run
chk "lock free -> manager:down" 'has "manager:down"'
reset

: >"$STATE_DIR/ALERT-claude-work"; run
chk "ALERT-claude-work -> manager:abandoned" 'has "manager:abandoned"'
reset

# M2: wakes at NOW-20min and NOW-10min, status older than both
echo "$(stamp $((NOW-1200))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
echo "$(stamp $((NOW-600))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
status $((NOW-3000)); run
chk "2 wakes, no response -> manager:noresponse" 'has "manager:noresponse"'
status $((NOW-500)); run
chk "status after the last wake -> fine" '! has "manager:noresponse"'
status $((NOW-900)); run
chk "answered the older wake, missed the newer: 1 miss only" '! has "manager:noresponse"'
reset
echo "$(stamp $((NOW-600))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
status $((NOW-3000)); run
chk "only 1 wake -> not yet" '! has "manager:noresponse"'
reset
echo "$(stamp $((NOW-1200))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
echo "$(stamp $((NOW-100))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
status $((NOW-3000)); run
chk "newest wake still inside grace -> not judged" '! has "manager:noresponse"'
reset
echo "$(stamp $((NOW+4000))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
echo "$(stamp $((NOW+5000))) wake: woke Claude: x" >>"$STATE_DIR/claude-work.log"
run
chk "wake lines in the future (clock jump) ignored" '! has "manager:noresponse"'
reset
echo "garbage line" >>"$STATE_DIR/claude-work.log"; echo "{bad" >"$WATCHDOG_STATUS"; run
chk "malformed log and status: no crash" 'has "0 problem(s)" && [ $RC = 0 ]'

# M3
reset
echo "$((NOW-600))" >>"$STATE_DIR/claude-work.starts"
run
chk "start without transcript write -> manager:restart" 'has "manager:restart"'
touch -d "@$((NOW-300))" "$T/tr/a.jsonl"; run
chk "transcript written after start -> fine" '! has "manager:restart"'
reset
echo "$((NOW-600)) boot" >>"$STATE_DIR/claude-work.starts"; run
chk "boot start not judged" '! has "manager:restart"'
reset
echo "$((NOW-60))" >>"$STATE_DIR/claude-work.starts"; run
chk "start inside grace not judged" '! has "manager:restart"'

# workers
reset; alarm 'echo "claude2 NO CARDS: none (7 min)"'; run
chk "worker-alarm line -> worker problem" 'has "worker:claude2 NO CARDS: none"'
alarm 'exit 3'; run
chk "worker-alarm failing -> watchdog:alarm" 'has "watchdog:alarm"'
alarm 'echo "claude2 NO CARDS: none (7 min)"'
rm -f "$STATE_DIR/watchdog-state.json"
run; run; run
chk "streak grows; level caps at 3" 'grep -q "\"level\": 3" "$STATE_DIR/watchdog.json"'
alarm 'echo "claude2 NO CARDS: none (22 min)"'; run
chk "age change keeps the same key (streak 4)" 'grep -q "\"streak\": 4" "$STATE_DIR/watchdog.log"'
alarm 'echo "router NO CARDS: none; free: claude2, claude3 (25 min)"'; run
alarm 'echo "router NO CARDS: none; free: claude3 (26 min)"'; run
chk "free-list change keeps one key: streak 2 (#1064)" 'grep -q "\"streak\": 2" "$STATE_DIR/watchdog.log" && ! grep -q "\"key\": \"[^\"]*free:" "$STATE_DIR/watchdog.log"'
alarm 'exit 0'; run
chk "cleared problem logs fixed" 'grep -q "\"event\": \"fixed\"" "$STATE_DIR/watchdog.log"'
chk "after fixed, streak state is empty" 'grep -q "\"streaks\": {}" "$STATE_DIR/watchdog-state.json"'

# remote workers (#471): fake ssh, fake roster, fake routes.db
rsetup() {
  reset
  printf 'example.com w9 2\n' >"$T/roster"
  python3 - "$T/routes.db" "${RSTART:-$((NOW-60))}" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("DROP TABLE IF EXISTS routes")
c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER,"
          " pid INTEGER, state TEXT, pr TEXT, st INTEGER, miss INTEGER)")
c.execute("INSERT INTO routes VALUES(77,'w9',?,4242,'running',NULL,555,0)", (int(sys.argv[2]),))
c.commit()
PY
  : >"$T/ssh.log"
  export ROUTE_ROSTER=$T/roster ROUTE_DB=$T/routes.db ROUTE_SSH=$T/fakessh
}
fakessh() { printf '#!/bin/sh\necho "$@" >>%s\n%s\n' "$T/ssh.log" "$1" >"$T/fakessh"; chmod +x "$T/fakessh"; }
ALIVE='echo "{\"user\":\"w9\",\"routes\":[{\"card\":77,\"pid\":4242,\"start\":555,\"state\":\"running\",\"rc\":null}],\"status\":null}"'
DEAD='echo "{\"user\":\"w9\",\"routes\":[{\"card\":77,\"pid\":4242,\"start\":555,\"state\":\"dead\",\"rc\":null}],\"status\":null}"'
export ROUTE_REMOTE=1
rsetup; fakessh "$ALIVE"; run
chk "remote ok: no problem" 'has "0 problem(s)"'
chk "remote ok: ssh asked status as ctl@HOST" 'grep -q "ctl@example.com status" "$T/ssh.log"'
# the default ssh prefix is the router's: BatchMode, ConnectTimeout=10
chk "default ssh prefix is BatchMode + ConnectTimeout=10" 'python3 -I -c "
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader(\"r\", sys.argv[1]); s = u.spec_from_loader(\"r\", l)
x = u.module_from_spec(s); l.exec_module(x)
sys.exit(not (\"BatchMode=yes\" in x.SSH_DEFAULT and \"ConnectTimeout=10\" in x.SSH_DEFAULT))" "$D/tools/route-cards-to-workers"'
fakessh "$DEAD"; run
chk "remote run not running -> CRASHED, same line as local" 'has "worker:w9 CRASHED: #77 process gone, router did not clean up"'
# #1957: builds new: routes.db is stale, no remote CRASHED from it
mkdir -p "$T/cut/cutover"; echo new >"$T/cut/cutover/builds"; run
chk "builds new: stale routes.db row, no CRASHED" '! has CRASHED'
rm -rf "$T/cut"

fakessh 'echo "{\"user\":\"w9\",\"routes\":[],\"status\":null}"'; run
chk "remote route missing from status -> CRASHED" 'has "w9 CRASHED: #77"'
fakessh 'echo "{\"user\":\"w9\",\"routes\":[{\"card\":77,\"pid\":9,\"start\":555,\"state\":\"running\"}]}"'; run
chk "remote pid differs (recycled) -> CRASHED" 'has "w9 CRASHED: #77"'
# host down: exit 255, twice within the hour = one alarm event, no wake
rsetup; fakessh 'echo "ssh: connect timed out" >&2; exit 255'
run; run
chk "host down -> remote:HOST:down" 'has "remote:example.com:down"'
chk "host down: one alarm in the hour" '[ "$(grep -c "\"event\": \"alarm\"" "$STATE_DIR/watchdog.log")" = 1 ]'
chk "host down: ssh only ever asked status (no wake)" '! grep -v " status$" "$T/ssh.log" | grep -q .'
chk "host down: no CRASHED for its routes" '! has "CRASHED"'
OLDNOW=$NOW; NOW=$((NOW+3700)); run
chk "an hour later: second alarm" '[ "$(grep -c "\"event\": \"alarm\"" "$STATE_DIR/watchdog.log")" = 2 ]'
NOW=$OLDNOW
rsetup; fakessh 'sleep 5'; ROUTE_SSH_TIMEOUT=1 run
chk "ssh hangs -> down, run still ends" 'has "remote:example.com:down"'
# slow answer (#1116): slower than 1 s but inside the timeout = healthy
rsetup; fakessh "sleep 1.2; $ALIVE"; ROUTE_SSH_TIMEOUT=10 run
chk "slow answer inside the timeout: healthy" 'has "0 problem(s)"'
# host back (#1116): down, then answering again = fixed, and the next
# outage alarms at once (the hourly gap was reset)
rsetup; fakessh 'exit 255'; run
fakessh "$ALIVE"; run
chk "host back: down key fixed" 'grep -q "\"event\": \"fixed\", \"key\": \"remote:example.com:down\"" "$STATE_DIR/watchdog.log" && has "0 problem(s)"'
fakessh 'exit 255'; NOW=$((NOW+60)) run; NOW=$OLDNOW
chk "host down again after back: new alarm at once" '[ "$(grep -c "\"event\": \"alarm\"" "$STATE_DIR/watchdog.log")" = 2 ]'
# same thresholds as worker-alarm: HUNG at 15 min without a step, LONG over 70
STEP='\"status\":\"{\\\"time\\\": '
alive_step() { echo "echo \"{\\\"user\\\":\\\"w9\\\",\\\"routes\\\":[{\\\"card\\\":77,\\\"pid\\\":4242,\\\"start\\\":555,\\\"state\\\":\\\"running\\\"}],\\\"status\\\":\\\"{\\\\\\\"time\\\\\\\": $1}\\\"}\""; }
RSTART=$((NOW-600)) rsetup; fakessh "$(alive_step $((NOW-60)))"; run
chk "remote: fresh step, 10 min run: healthy" 'has "0 problem(s)"'
RSTART=$((NOW-1200)) rsetup; fakessh "$ALIVE"; run
chk "remote: 20 min, no step: HUNG, key without minutes" 'has "worker:w9 HUNG: #77:" && has "no new step for 20 min"'
RSTART=$((NOW-1200)) rsetup; fakessh "$(alive_step $((NOW-60)))"; run
chk "remote: old start but recent step: not hung" 'has "0 problem(s)"'
RSTART=$((NOW-5000)) rsetup; fakessh "$(alive_step $((NOW-60)))"; run
chk "remote: 83 min run: LONG" 'has "worker:w9 LONG: #77:" && ! has "HUNG"'
RSTART=$((NOW-1200)) rsetup; fakessh "$ALIVE"; ALARM_HUNG_MIN=30 run
chk "remote: ALARM_HUNG_MIN is the shared threshold" 'has "0 problem(s)"'
rsetup; fakessh 'echo not-json'; run
chk "bad answer -> down" 'has "remote:example.com:down"'
# ROUTE_REMOTE unset: no ssh call at all
rsetup; fakessh "$DEAD"; (unset ROUTE_REMOTE; OUT=$(WATCHDOG_NOW=$NOW python3 "$S" 2>&1); echo "$OUT" >"$T/out")
OUT=$(cat "$T/out")
chk "ROUTE_REMOTE unset: no ssh call, no problem" '[ ! -s "$T/ssh.log" ] && has "0 problem(s)"'
unset ROUTE_REMOTE ROUTE_ROSTER ROUTE_DB ROUTE_SSH

# M4 relay (#474): fake secretary.db; created times are UTC text
sdb() {  # sdb "MINUTES_AGO TRIES SENT(0/1)" ...
  python3 - "$STATE_DIR/secretary.db" "$NOW" "$@" <<'PY'
import sqlite3, sys, time
c = sqlite3.connect(sys.argv[1]); now = int(sys.argv[2])
c.execute("CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER,"
          " body TEXT, created TEXT, tries INTEGER DEFAULT 0, last_error TEXT,"
          " sent_at TEXT, repo TEXT)")
for r in sys.argv[3:]:
    m, tries, sent = map(int, r.split())
    t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now - m * 60))
    c.execute("INSERT INTO outbox(issue, body, created, tries, sent_at)"
              " VALUES(1, 'x', ?, ?, ?)", (t, tries, t if sent else None))
c.commit()
PY
}
reset; run
chk "relay: no secretary.db -> silent" 'has "0 problem(s)"'
reset; sdb "14 0 0"; run
chk "relay: unsent 14 min -> fine" 'has "0 problem(s)"'
reset; sdb "15 0 0"; run
chk "relay: unsent 15 min -> relay:unsent" 'has "relay:unsent"'
chk "relay: never tried is not failing" '! has "relay:failing"'
reset; sdb "60 3 1" "120 0 1"; run
chk "relay: old rows already sent -> fine" 'has "0 problem(s)"'
reset; sdb "11 2 0"; run
chk "relay: tried, unsent 11 min -> failing" 'has "relay:failing" && ! has "relay:unsent"'
reset; sdb "10 2 0"; run
chk "relay: tried, 10 min -> not failing yet" '! has "relay:failing"'
reset; sdb "20 1 0"; run; run
chk "relay: streak grows like other keys" 'grep -q "\"key\": \"relay:unsent\", \"level\": 2" "$STATE_DIR/watchdog.log"'
reset; sdb "30 3 0"; python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("update outbox set last_error=?", ("dead: gh: Not Found (HTTP 404)",)); c.commit()' "$STATE_DIR/secretary.db"; run
chk "relay: dead row (404 x3, #910) -> not failing/unsent" 'has "0 problem(s)"'
reset; echo "not a database" >"$STATE_DIR/secretary.db"; run
chk "relay: malformed db -> watchdog:relay, no crash" 'has "watchdog:relay" && [ $RC = 0 ]'
reset; python3 -c 'import sqlite3,sys; sqlite3.connect(sys.argv[1]).execute("create table t(x)")' "$STATE_DIR/secretary.db"; run
chk "relay: db without outbox -> watchdog:relay" 'has "watchdog:relay"'
reset; sdb "20 0 0"; S0=$(md5sum <"$STATE_DIR/secretary.db"); run
chk "relay: db left unchanged (read-only)" '[ "$(md5sum <"$STATE_DIR/secretary.db")" = "$S0" ]'

# STOP-ALL: silent, except stopall:unfinished (#474). Fake /proc;
# rm uses ${T:?} so an empty T can never mean the real /proc.
export PROC=$T/proc
leader() { mkdir -p "${T:?}/proc/$1"; printf '%s\0' "${@:2}" >"$T/proc/$1/cmdline"; }
sreset() { reset; rm -rf "${T:?}/proc"; mkdir -p "$T/proc"; : >"$STATE_DIR/STOP-ALL"; }
sstat() { printf '{"state":"%s","at":"x","detail":"x"}' "$1" >"$STATE_DIR/stop-all.status"; }
sreset; : >"$STATE_DIR/ALERT-claude-work"; sdb "60 3 0"; run
chk "STOP-ALL: silent (no status yet)" 'has "0 problem(s)"'
sstat stopping; leader 101 as-worker claude3 route-77; run
chk "STOP-ALL stopping, leader + lock: not done yet, silent" 'has "0 problem(s)"'
sstat stopped; run
chk "STOP-ALL done, leader left -> stopall:unfinished" 'has "stop did not finish: 1 worker leader(s)"'
chk "  and lock held is named too" 'has "manager lock still held"'
rm -rf "${T:?}/proc/101"; run
chk "STOP-ALL done, no leader, lock held -> unfinished" 'has "stopall:unfinished" && ! has "leader"'
unhold; run
chk "STOP-ALL done, all stopped -> silent" 'has "0 problem(s)"'
chk "  the cleared key logs fixed" 'grep -q "\"event\": \"fixed\", \"key\": \"stopall:unfinished\"" "$STATE_DIR/watchdog.log"'
leader 102 grep as-worker route-77; leader 103 /usr/bin/bash; run
chk "STOP-ALL done: grep for a leader is not a leader" 'has "0 problem(s)"'
sstat failed; leader 104 /x/as-worker claude2 route-5; run
chk "STOP-ALL failed (it said so itself) -> silent" 'has "0 problem(s)"'
echo "{bad" >"$STATE_DIR/stop-all.status"; run
chk "STOP-ALL malformed status -> silent, no crash" 'has "0 problem(s)" && [ $RC = 0 ]'
unset PROC

# escalation ladder + caps (#478): fake secretary logs its args
fakesec() { printf '#!/bin/sh\nfor a; do printf "%%s|" "$a"; done >>%s\necho >>%s\n%s\n' "$T/sec.log" "$T/sec.log" "$1" >"$T/fakesec"; chmod +x "$T/fakesec"; }
esetup() { reset; fakesec 'exit 0'; : >"$T/sec.log"; }
says() { grep -c '^say|' "$T/sec.log"; }
items() { grep -c '^add-local|' "$T/sec.log"; }
NC="claude2 NO CARDS: none (7 min)"
esetup; alarm "echo '$NC'"; run; run; run
chk "OFF: secretary never called" '[ ! -s "$T/sec.log" ]'
chk "OFF: would_escalate item at level 2" 'grep -q "\"action\": \"item\".*\"event\": \"would_escalate\"" "$STATE_DIR/watchdog.log"'
chk "OFF: would_escalate comment at level 3, card 262" 'grep -q "\"action\": \"comment\", \"card\": 262.*would_escalate" "$STATE_DIR/watchdog.log"'
export WATCHDOG_ESCALATE=1
esetup; alarm "echo '$NC'"; run
chk "ON level 1: log only" '[ ! -s "$T/sec.log" ]'
run
chk "ON level 2: one secretary item (add-local alert)" '[ "$(items)" = 1 ] && grep -q "^add-local|alert|watchdog: worker:claude2 NO CARDS: none|" "$T/sec.log"'
chk "ON level 2: no comment yet" '[ "$(says)" = 0 ]'
run
chk "ON level 3: comment on #262 as L4 service" 'grep -q "^say|--no-ask|--as|L4 service|o/board#262|Office watchdog: " "$T/sec.log"'
chk "ON level 3: logged escalated" 'grep -q "\"event\": \"escalated\"" "$STATE_DIR/watchdog.log"'
run; run
chk "same key within 6 h: capped, still 1 comment, 1 item" '[ "$(says)" = 1 ] && [ "$(items)" = 1 ] && grep -q "\"why\": \"key 6h\"" "$STATE_DIR/watchdog.log"'
OLDNOW=$NOW; NOW=$((NOW+6*3600)); run
chk "same key after 6 h: second comment" '[ "$(says)" = 2 ]'
alarm 'exit 0'; run
chk "clear: fixed logged, nothing sent" '[ "$(says)" = 2 ] && grep -q "\"event\": \"fixed\"" "$STATE_DIR/watchdog.log"'
NOW=$OLDNOW
esetup; alarm 'echo "w9 CRASHED: #77 process gone"'; run; run; run
chk "worker key with #77: comment on the worker card" 'grep -q "^say|--no-ask|--as|L4 service|o/board#77|" "$T/sec.log"'
# #768: no board repo known -> no say at all (never a bare #N), logged
esetup; alarm 'echo "w9 CRASHED: #77 process gone"'
REPO='' BOARD_CONFIG=$T/none run; REPO='' BOARD_CONFIG=$T/none run; REPO='' BOARD_CONFIG=$T/none run
chk "no board repo: no say, escalate_failed names it" '[ "$(says)" = 0 ] && grep -q "escalate_failed.*no board repo" "$STATE_DIR/watchdog.log"'
# manager down: level 2 skips the item and comments at once
esetup; unhold; run
chk "manager down level 1: log only" '[ ! -s "$T/sec.log" ]'
run
chk "manager down level 2: comment, no item" '[ "$(says)" = 1 ] && [ "$(items)" = 0 ] && grep -q "o/board#262|Office watchdog: no Claude holds" "$T/sec.log"'
# relay down: ALERT-watchdog, never the outbox
esetup; sdb "20 0 0"; alarm "echo '$NC'"; run; run
chk "relay key level 2 -> ALERT-watchdog" 'grep -q "relay:unsent" "$STATE_DIR/ALERT-watchdog"'
chk "relay down: other key level 2 is still an item" '[ "$(items)" = 1 ] && [ "$(says)" = 0 ]'
run
chk "relay down: level 3 comment goes to ALERT, not say" '[ "$(says)" = 0 ] && grep -q "key worker:claude2 NO CARDS" "$STATE_DIR/ALERT-watchdog"'
(unset WATCHDOG_ESCALATE; esetup; sdb "20 0 0"; run; run; run; [ ! -e "$STATE_DIR/ALERT-watchdog" ] && echo none; unhold) >"$T/out" 2>&1
chk "OFF: no ALERT file written" 'grep -q none "$T/out"'
# day cap: 4 keys at level 3 -> 3 comments
esetup; alarm 'printf "a1 X\na2 X\na3 X\na4 X\n"'; run; run; run
chk "day cap: 3 comments, 4th capped" '[ "$(says)" = 3 ] && grep -q "\"key\": \"worker:a4 X\", \"time\": [0-9]*, \"why\": \"day\"" "$STATE_DIR/watchdog.log"'
# day rollover: yesterday's count does not block today
TODAY=$(date -d "@$NOW" +%F)
dstate() { printf '{"streaks":{"worker:claude2 NO CARDS: none":{"n":2,"first":0}},"caps":{"day":{"date":"%s","n":3}}}' "$1" >"$STATE_DIR/watchdog-state.json"; }
esetup; alarm "echo '$NC'"; dstate "$TODAY"; run
chk "3 sent today: capped" '[ "$(says)" = 0 ]'
dstate 2000-01-01; run
chk "3 sent on an older day: rolls over, sends" '[ "$(says)" = 1 ] && grep -q "\"date\": \"$TODAY\", \"n\": 1" "$STATE_DIR/watchdog-state.json"'
# a failed send is logged and not counted: next run tries again
esetup; fakesec 'echo boom >&2; exit 1'; alarm "echo '$NC'"; run; run; run
chk "send fails -> escalate_failed with rc" 'grep -q "\"event\": \"escalate_failed\".*\"rc\": 1" "$STATE_DIR/watchdog.log"'
fakesec 'exit 0'; : >"$T/sec.log"; run
chk "  not counted: next run sends" '[ "$(says)" = 1 ]'
unset WATCHDOG_ESCALATE

# deploy alarms and the urgent tier (#1178)
dl() { printf '%s deploy-main: %s\n' "$(stamp "$1")" "$2" >>"$STATE_DIR/deploy-alarm.txt"; }
DM="health check failed"
esetup; dl $((NOW-23*3600)) "$DM"; dl $((NOW-23*3600+60)) "$DM"; dl $((NOW-25*3600)) "old one"
echo "garbage" >>"$STATE_DIR/deploy-alarm.txt"; run
chk "deploy line 23 h old -> key deploy:MSG" 'has "deploy:$DM"'
chk "same message twice -> one key" '[ "$(grep -c "deploy:$DM" <<<"$OUT")" = 1 ]'
chk "deploy line 25 h old -> ignored" '! has "old one"'
esetup; run
chk "no deploy-alarm.txt -> no problem" 'has "0 problem(s)"'
# #1472: a clean deploy-main run clears older alarm lines
AL="fetch failed"
esetup; dl $((NOW-3600)) "$AL"; echo $((NOW-1800)) >"$STATE_DIR/deploy-ok-stamp"; run
chk "alarm, then newer ok stamp -> no key" '! has "deploy:$AL"'
esetup; dl $((NOW-1800)) "$AL"; echo $((NOW-3600)) >"$STATE_DIR/deploy-ok-stamp"; run
chk "ok stamp, then newer alarm -> key" 'has "deploy:$AL"'
esetup; dl $((NOW-3600)) "$AL"; touch -d "@$((NOW-7200))" "$STATE_DIR/deploy-last-commit.txt"; run
chk "no stamp, older last-commit mtime -> key" 'has "deploy:$AL"'
esetup; dl $((NOW-3600)) "$AL"; touch -d "@$((NOW-1800))" "$STATE_DIR/deploy-last-commit.txt"; run
chk "no stamp, newer last-commit mtime -> no key" '! has "deploy:$AL"'
esetup; dl $((NOW-3600)) "$AL"; echo junk >"$STATE_DIR/deploy-ok-stamp"; touch -d "@$((NOW-1800))" "$STATE_DIR/deploy-last-commit.txt"; run
chk "bad stamp -> falls back to last-commit mtime" '! has "deploy:$AL"'
presets() { printf '{"streaks": {"%s": {"n": %s, "first": 1}}}' "$1" "$2" >"$STATE_DIR/watchdog-state.json"; }
uitems() { grep -c '^add-local|alert|watchdog urgent: ' "$T/sec.log"; }
export WATCHDOG_ESCALATE=1
K="worker:claude2 NO CARDS: none"
esetup; alarm "echo '$NC'"; presets "$K" 46; run
chk "streak 47 -> no urgent item" '[ "$(uitems)" = 0 ]'
run
chk "streak 48 -> one urgent item for the key" '[ "$(uitems)" = 1 ] && grep -q "watchdog urgent: $K|" "$T/sec.log"'
run
chk "streak 49 -> still one" '[ "$(uitems)" = 1 ]'
OLDNOW=$NOW; NOW=$((NOW+26*3600)); run
chk "next day -> one more" '[ "$(uitems)" = 2 ]'
NOW=$OLDNOW
esetup; fakesec 'exit 1'; alarm "echo '$NC'"; presets "$K" 47; run; fakesec 'exit 0'; run
chk "failed urgent send is retried (2 calls, 1 escalated)" '[ "$(uitems)" = 2 ] && [ "$(grep -c "\"action\": \"urgent\".*\"event\": \"escalated\"\|\"event\": \"escalated\".*\"action\": \"urgent\"" "$STATE_DIR/watchdog.log")" = 1 ]'
unset WATCHDOG_ESCALATE
esetup; alarm "echo '$NC'"; presets "$K" 47; run
chk "OFF: urgent only logged" '[ ! -s "$T/sec.log" ] && grep -q "\"action\": \"urgent\"" "$STATE_DIR/watchdog.log"'

# alarm agent inbox, allowlist, key normalizing, hold (#1179)
ib() { if [ -f "$STATE_DIR/alarm-inbox.jsonl" ]; then wc -l <"$STATE_DIR/alarm-inbox.jsonl"; else echo 0; fi; }
SK="worker:claude3 STUCK PR: #12 PR 34 still needs a fix"
esetup; alarm "echo 'claude3 STUCK PR: #12 PR 34 still needs a fix after 2 fix runs'"; presets "$SK" 4; run
chk "streak 5 -> no inbox line" '[ "$(ib)" = 0 ]'
alarm "echo 'claude3 STUCK PR: #12 PR 34 still needs a fix after 3 fix runs'"; run
chk "streak 6 (count changed) -> one inbox line" '[ "$(ib)" = 1 ]'
chk "  line has key, first, msg" 'python3 -c "import json,sys; d=json.loads(open(sys.argv[1]).readline()); sys.exit(not (d[\"key\"]==sys.argv[2] and d[\"first\"]==1 and \"after 3 fix runs\" in d[\"msg\"]))" "$STATE_DIR/alarm-inbox.jsonl" "$SK"'
# streak 7, 8, then jump to 47 (41 real runs cost 5 s, #1407)
run; run; presets "$SK" 46; run
chk "streak 7-47 -> no more lines" '[ "$(ib)" = 1 ]'
esetup; alarm "printf '%s\n' 'claude2 LONG: #5 running 80 min' 'claude2 HUNG: #5 no new step for 20 min'"; run
chk "LONG key drops running N min" 'grep -q "\"worker:claude2 LONG: #5\"" "$STATE_DIR/watchdog.log"'
chk "HUNG key drops for N min" 'grep -q "\"worker:claude2 HUNG: #5 no new step\"" "$STATE_DIR/watchdog.log"'
alarm "printf '%s\n' 'claude2 LONG: #5 running 95 min' 'claude2 HUNG: #5 no new step for 35 min'"; run
chk "changed counts keep one streak" '[ "$(grep -c "\"streak\": 2" "$STATE_DIR/watchdog.log")" = 2 ]'
# #1368: card list and count in a line must not split a streak
esetup; alarm "printf '%s\n' 'claude2 START FAILS: #5 did not start; see log' 'router ALL IDLE: 7 worker-ok cards Queued, no worker running'"; run
alarm "printf '%s\n' 'claude2 START FAILS: #5 #6 did not start; see log' 'router ALL IDLE: 9 worker-ok cards Queued, no worker running'"; run
chk "START FAILS / ALL IDLE: changed lists keep one streak" '[ "$(grep -c "\"streak\": 2" "$STATE_DIR/watchdog.log")" = 2 ]'
# #1537: numbers that move inside a line must not split a streak
esetup; alarm "printf '%s\n' 'claude2 LOW-BUSY claude2 61% 3h (no-cards 40m)' 'flow SLOW-DISPATCH: free worker -> next card p95 300 s over 4 starts' 'flow LOW-SUPPLY: 1 startable cards for 2 free workers for 10 min; causes: a' 'claude2 HOST-BUSY claude2 12m load 9.1 top: x' 'MERGE STALLED: PR 5 approved, CI green, no merge for 2 h'"; run
alarm "printf '%s\n' 'claude2 LOW-BUSY claude2 58% 3h (no-cards 55m)' 'flow SLOW-DISPATCH: free worker -> next card p95 410 s over 5 starts' 'flow LOW-SUPPLY: 0 startable cards for 3 free workers for 14 min; causes: b' 'claude2 HOST-BUSY claude2 13m load 8.0 top: y' 'MERGE STALLED: PR 5 approved, CI green, no merge for 3 h'"; run
chk "moving numbers (LOW-BUSY, SLOW-DISPATCH, LOW-SUPPLY, HOST-BUSY, MERGE STALLED) keep one streak" '[ "$(grep -c "\"streak\": 2" "$STATE_DIR/watchdog.log")" = 5 ]'
# #2665: cause, % and lists that move inside a line keep one streak
esetup; alarm "printf '%s\n' 'claude2 OLD PR: #5 PR 7 open 5 h (limit 4) reason no-ok' 'claude2 DISK: root disk 91% full (limit 90%); free space there' 'flow RETIRED-KEY: 2 delegate keys retired or over-claimed with no card (3 user priority): a, b'"; run
alarm "printf '%s\n' 'claude2 OLD PR: #5 PR 7 open 13 h (limit 4) reason ci-red ESCALATE (over 3x limit)' 'claude2 DISK: root disk 95% full (limit 90%); free space there' 'flow RETIRED-KEY: 3 delegate keys retired or over-claimed with no card (4 user priority): a, b, c'"; run
chk "OLD PR reason, DISK %, RETIRED-KEY list keep one streak" '[ "$(grep -c "\"streak\": 2" "$STATE_DIR/watchdog.log")" = 3 ]'
# #2975: text joined to ALL IDLE, ROUTER DEAD minutes, ERRORS names, fleet names keep one streak
esetup; alarm "printf '%s\n' 'router ALL IDLE: 7 startable cards Queued, no worker running; check the router verdicts; LOW-BUSY claude2 61% 3h' 'router ROUTER DEAD: last run 20 min ago; check claude-wake.timer' 'router ROUTER ERRORS: steps failing: a, b; see log' 'flow LOW-BUSY fleet: claude2,claude3 no-cards 40m'"; run
alarm "printf '%s\n' 'router ALL IDLE: 8 startable cards Queued, no worker running; check the router verdicts; HOST-BUSY claude3 12m load 9' 'router ROUTER DEAD: last run 21 min ago; check claude-wake.timer' 'router ROUTER ERRORS: steps failing: c; see log' 'flow LOW-BUSY fleet: claude2,claude3,claude4 no-cards 55m'"; run
chk "ALL IDLE tail, ROUTER DEAD, ROUTER ERRORS, fleet names keep one streak" '[ "$(grep -c "\"streak\": 2" "$STATE_DIR/watchdog.log")" = 4 ]'
NCK="worker:claude2 NO CARDS: none"
esetup; alarm "echo '$NC'"; presets "$NCK" 5; run
chk "L4-only key at streak 6 -> no inbox line" '[ "$(ib)" = 0 ]'
export WATCHDOG_ESCALATE=1
esetup; alarm "echo 'claude3 STUCK PR: #12 PR 34 still needs a fix after 3 fix runs'"; presets "$SK" 4
printf '{"%s": 99}' "$SK" >"$STATE_DIR/alarm-handoffs.json"; run
chk "open handoff -> comment held" '[ ! -s "$T/sec.log" ] && grep -q "\"event\": \"held\"" "$STATE_DIR/watchdog.log"'
rm "$STATE_DIR/alarm-handoffs.json"; run
chk "no handoff -> comment sent" '[ "$(says)" = 1 ]'
esetup; alarm "echo '$NC'"; presets "$NCK" 4
printf '{"%s": 99}' "$NCK" >"$STATE_DIR/alarm-handoffs.json"; run
chk "handoff file cannot hold an L4-only key" '[ "$(says)" = 1 ]'
unset WATCHDOG_ESCALATE

# overlap
reset
exec 8>"$STATE_DIR/watchdog.lock"; flock -n 8
run
chk "overlapping run exits at once" 'has "another run holds the lock" && [ $RC = 0 ]'
exec 8>&-

echo "$P passed, $F failed"
[ "$F" = 0 ]
