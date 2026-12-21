#!/usr/bin/env bash
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
export SESSION_HEADLESS=0
# Tests for #481 (office-watchdog design 7): wake-idle-claude.sh alarms
# when the watchdog stopped; show-session-facts.sh shows its age.
# Fake STATE_DIR, fake systemctl (SYSTEMCTL_CMD), fake secretary, HOME
# in a temp dir (so real handoff/state files are never touched). No tmux:
# BOARD_CMD='' makes the wake script exit right after the check.
# Usage: bash tests/test_watchdog_age.sh [WAKE_SCRIPT] [FACTS_SCRIPT]
# shellcheck disable=SC2016
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
W=${1:-$HERE/wake-idle-claude.sh}
F=${2:-$HERE/show-session-facts.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T STATE_DIR=$T/state PROJECT_DIR=$T/p BOARD_CMD='' \
  SYSTEMCTL_CMD=$T/systemctl SECRETARY_CMD=$T/sec SNAPSHOT_LOG=$T/snap.log
mkdir -p "$STATE_DIR" "$PROJECT_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
# fake systemctl: timer "enabled" while $T/timer-on exists
printf '#!/bin/sh\necho "$@" >> "%s/sysctl-args"\n[ -e "%s/timer-on" ]\n' "$T" "$T" > "$T/systemctl"
# fake secretary: records each add-local call (one line per call)
printf '#!/bin/sh\n[ "$1" = add-local ] && echo "$2|$3" >> "%s/added"\nexit 0\n' "$T" > "$T/sec"
chmod +x "$T/systemctl" "$T/sec"
WJ=$STATE_DIR/watchdog.json LOG=$STATE_DIR/claude-work.log
alerts() { if [ -f "$LOG" ]; then grep -c "ALERT watchdog stopped" "$LOG"; else echo 0; fi; }
added() { if [ -f "$T/added" ]; then wc -l < "$T/added"; else echo 0; fi; }
wake() { sh "$W" >/dev/null 2>&1; }
reset() { rm -f "$LOG" "$T/added" "$STATE_DIR/watchdog-stale.alerted" "$WJ"; }

touch "$T/timer-on"; echo '{}' > "$WJ"; wake
check "1 timer on, fresh watchdog.json: quiet" '[ "$(alerts)" = 0 ] && [ "$(added)" = 0 ]'
check "1b asks systemctl --user about office-watchdog.timer" 'grep -q -- "--user is-enabled -q office-watchdog.timer" "$T/sysctl-args"'

touch -d '20 minutes ago' "$WJ"; wake
check "2 20 min old: one log alert + one secretary alert item" '[ "$(alerts)" = 1 ] && [ "$(added)" = 1 ] && grep -q "^alert|watchdog stopped (last run 20 min ago)$" "$T/added"'

wake; wake
check "3 two more runs within 6 h: no new alert (cap)" '[ "$(alerts)" = 1 ] && [ "$(added)" = 1 ]'

touch -d '361 minutes ago' "$STATE_DIR/watchdog-stale.alerted"; wake
check "4 cap stamp older than 6 h: alerts again" '[ "$(alerts)" = 2 ] && [ "$(added)" = 2 ]'

reset; wake
check "5 timer on, no watchdog.json: alert" '[ "$(alerts)" = 1 ] && grep -q "no watchdog.json" "$T/added"'

reset; rm -f "$T/timer-on"; echo '{}' > "$WJ"; touch -d '20 minutes ago' "$WJ"; wake
check "6 timer off (not installed), stale file: quiet" '[ "$(alerts)" = 0 ] && [ "$(added)" = 0 ]'

reset; touch "$T/timer-on"; touch "$STATE_DIR/STOP-ALL"; wake; rm -f "$STATE_DIR/STOP-ALL"
check "7 STOP-ALL set: quiet (does nothing at all)" '[ "$(alerts)" = 0 ] && [ "$(added)" = 0 ]'

printf '#!/bin/sh\nexit 1\n' > "$T/sec-bad"; chmod +x "$T/sec-bad"
reset; SECRETARY_CMD=$T/sec-bad sh "$W" >/dev/null 2>&1; SECRETARY_CMD=$T/sec-bad sh "$W" >/dev/null 2>&1
check "8 secretary fails: logged once, still capped" '[ "$(alerts)" = 1 ] && [ "$(grep -c "add-local failed" "$LOG")" = 1 ]'

# boundary and override (cover #476's W2, W3, W6)
reset; echo '{}' > "$WJ"; touch -d '14 minutes ago' "$WJ"; wake
check "8b 14 min old: quiet (under 15)" '[ "$(alerts)" = 0 ] && [ "$(added)" = 0 ]'
reset; echo '{}' > "$WJ"; touch -d '16 minutes ago' "$WJ"; wake
check "8c 16 min old: alerts (over 15)" '[ "$(alerts)" = 1 ] && [ "$(added)" = 1 ]'
reset; echo '{}' > "$WJ"; touch -d '3 minutes ago' "$WJ"; WATCHDOG_MAX_MIN=1 wake
check "8d WATCHDOG_MAX_MIN=1: 3 min file alerts" '[ "$(alerts)" = 1 ] && grep -q "limit 1 min" "$LOG"'

# show-session-facts.sh: one "Office watchdog" line
facts() { SECRETARY_CMD='' sh "$F" < /dev/null 2>&1 | sed -n '/Office watchdog/{p;n;/^  WARNING/p;}'; }
reset; echo '{}' > "$WJ"; out=$(facts)
check "9 facts: fresh file -> last run 0 min ago, no warning" '[[ "$out" == "- Office watchdog: last run 0 min ago" ]]'
touch -d '20 minutes ago' "$WJ"; out=$(facts)
check "10 facts: 20 min old, timer on -> flagged" '[[ "$out" == *"last run 20 min ago"*"WARNING: over 15 min"* ]]'
rm -f "$T/timer-on"; out=$(facts)
check "11 facts: 20 min old, timer off -> age, no warning" '[[ "$out" == "- Office watchdog: last run 20 min ago (timer not installed)" ]]'
rm -f "$WJ"; out=$(facts)
check "12 facts: no file, timer off -> not installed" '[[ "$out" == "- Office watchdog: not installed" ]]'
touch "$T/timer-on"; out=$(facts)
check "13 facts: no file, timer on -> never ran, flagged" '[[ "$out" == *"never ran"*"WARNING"* ]]'
echo '{}' > "$WJ"; touch -d '14 minutes ago' "$WJ"; out=$(facts)
check "14 facts: 14 min, timer on -> no warning" '[[ "$out" == "- Office watchdog: last run 14 min ago" ]]'
touch -d '16 minutes ago' "$WJ"; out=$(facts)
check "15 facts: 16 min, timer on -> flagged" '[[ "$out" == *"16 min ago"*"WARNING: over 15 min"* ]]'
touch -d '3 minutes ago' "$WJ"; out=$(WATCHDOG_MAX_MIN=1 facts)
check "16 facts: WATCHDOG_MAX_MIN=1, 3 min -> flagged" '[[ "$out" == *"3 min ago"*"WARNING: over 1 min"* ]]'

echo "watchdog-age: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
