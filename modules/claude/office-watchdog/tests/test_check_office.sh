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
reset() {
  rm -rf "$STATE_DIR" "$TR" "$T/tr"; mkdir -p "$STATE_DIR/status" "$T/tr"
  alarm 'exit 0'
  : >"$STATE_DIR/claude-work.log"
  # a live manager: hold the lock in the background
  unhold
  flock "$CLAUDE_LOCK" sleep 600 & HOLD=$!; sleep 0.2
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
alarm 'exit 0'; run
chk "cleared problem logs fixed" 'grep -q "\"event\": \"fixed\"" "$STATE_DIR/watchdog.log"'
chk "after fixed, streak state is empty" 'grep -q "\"streaks\": {}" "$STATE_DIR/watchdog-state.json"'

# remote workers (#471): fake ssh, fake roster, fake routes.db
rsetup() {
  reset
  printf 'vps2.example w9 2\n' >"$T/roster"
  python3 - "$T/routes.db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("DROP TABLE IF EXISTS routes")
c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER,"
          " pid INTEGER, state TEXT, pr TEXT, st INTEGER, miss INTEGER)")
c.execute("INSERT INTO routes VALUES(77,'w9',1,4242,'running',NULL,555,0)")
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
chk "remote ok: ssh asked status as ctl@HOST" 'grep -q "ctl@vps2.example status" "$T/ssh.log"'
# the default ssh prefix is the router's: BatchMode, ConnectTimeout=10
chk "default ssh prefix is BatchMode + ConnectTimeout=10" 'python3 -I -c "
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader(\"r\", sys.argv[1]); s = u.spec_from_loader(\"r\", l)
x = u.module_from_spec(s); l.exec_module(x)
sys.exit(not (\"BatchMode=yes\" in x.SSH_DEFAULT and \"ConnectTimeout=10\" in x.SSH_DEFAULT))" "$D/tools/route-cards-to-workers"'
fakessh "$DEAD"; run
chk "remote run not running -> CRASHED, same line as local" 'has "worker:w9 CRASHED: #77 process gone, router did not clean up"'
fakessh 'echo "{\"user\":\"w9\",\"routes\":[],\"status\":null}"'; run
chk "remote route missing from status -> CRASHED" 'has "w9 CRASHED: #77"'
fakessh 'echo "{\"user\":\"w9\",\"routes\":[{\"card\":77,\"pid\":9,\"start\":555,\"state\":\"running\"}]}"'; run
chk "remote pid differs (recycled) -> CRASHED" 'has "w9 CRASHED: #77"'
# host down: exit 255, twice within the hour = one alarm event, no wake
rsetup; fakessh 'echo "ssh: connect timed out" >&2; exit 255'
run; run
chk "host down -> remote:HOST:down" 'has "remote:vps2.example:down"'
chk "host down: one alarm in the hour" '[ "$(grep -c "\"event\": \"alarm\"" "$STATE_DIR/watchdog.log")" = 1 ]'
chk "host down: ssh only ever asked status (no wake)" '! grep -v " status$" "$T/ssh.log" | grep -q .'
chk "host down: no CRASHED for its routes" '! has "CRASHED"'
OLDNOW=$NOW; NOW=$((NOW+3700)); run
chk "an hour later: second alarm" '[ "$(grep -c "\"event\": \"alarm\"" "$STATE_DIR/watchdog.log")" = 2 ]'
NOW=$OLDNOW
rsetup; fakessh 'sleep 5'; ROUTE_SSH_TIMEOUT=1 run
chk "ssh hangs -> down, run still ends" 'has "remote:vps2.example:down"'
rsetup; fakessh 'echo not-json'; run
chk "bad answer -> down" 'has "remote:vps2.example:down"'
# ROUTE_REMOTE unset: no ssh call at all
rsetup; fakessh "$DEAD"; (unset ROUTE_REMOTE; OUT=$(WATCHDOG_NOW=$NOW python3 "$S" 2>&1); echo "$OUT" >"$T/out")
OUT=$(cat "$T/out")
chk "ROUTE_REMOTE unset: no ssh call, no problem" '[ ! -s "$T/ssh.log" ] && has "0 problem(s)"'
unset ROUTE_REMOTE ROUTE_ROSTER ROUTE_DB ROUTE_SSH

# STOP-ALL
reset; : >"$STATE_DIR/ALERT-claude-work"; : >"$STATE_DIR/STOP-ALL"; run
chk "STOP-ALL: silent" 'has "0 problem(s)"'

# overlap
reset
exec 8>"$STATE_DIR/watchdog.lock"; flock -n 8
run
chk "overlapping run exits at once" 'has "another run holds the lock" && [ $RC = 0 ]'
exec 8>&-

echo "$P passed, $F failed"
[ "$F" = 0 ]
