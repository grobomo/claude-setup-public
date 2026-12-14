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
