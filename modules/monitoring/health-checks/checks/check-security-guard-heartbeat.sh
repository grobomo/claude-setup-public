#!/bin/sh
# check-security-guard-heartbeat.sh [MAX_AGE_SEC] (#258, plan design
# point 7): the security guard (modules/monitoring/security-guard)
# writes "EPOCH FINDINGS" to its last-run file on every check. If the
# time in it is old or the file is gone, the guard has silently
# stopped: nobody would see drift. Silence is the failure to catch.
# Not installed yet (no env file) = ok, so merging this opens no card.
# Test hooks: GUARD_STATE (state dir), GUARD_ENV (install marker).
set -eu
max=${1:-3600}
env=${GUARD_ENV:-$HOME/.config/claude-setup/security-guard.env}
f=${GUARD_STATE:-$HOME/.local/state/claude-setup/security-guard}/last-run
[ -e "$env" ] || { echo "security-guard not installed (no $env)"; exit 0; }
[ -r "$f" ] || { echo "security-guard never ran: no $f"; exit 1; }
read -r t _ < "$f" || t=
case "$t" in ''|*[!0-9]*) echo "security-guard last-run unreadable"; exit 1;; esac
age=$(( $(date +%s) - t ))
[ "$age" -le "$max" ] || { echo "security-guard last ran ${age}s ago (max ${max}s)"; exit 1; }
echo "security-guard ran ${age}s ago"
