#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for the clock user job journal-flag-waits (#4378): listed by
# jobs.py, every 1 min, a refused row (hub down) is exit 0, and the
# job page says why it is in the fast lane (#4387).
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs-fast.d"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
man() { python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[sys.argv[2]]==int(sys.argv[3]) else 1)' "$J/journal-flag-waits.json" "$1" "$2"; }
chk "manifest: every 1" "man every 1"
chk "manifest: timeout 10" "man timeout 10"
echo '{"t":1,"card":7,"kind":"flag","text":"x"}' >"$T/flags"
chk "no hub: job exit 0, flag kept for retry" \
  "env HUB_SOCKET='$T/none' HUB_AGENT_TOKEN=t STATE_DIR='$T/st' ROUTE_FLAGS='$T/flags' '$J/journal-flag-waits' 2>/dev/null >/dev/null && grep -q '\"open\": \[\]' '$T/st/journal-flag-waits.json'"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^journal-flag-waits'"
H="$D/wiki/howto/job-journal-flag-waits.md"
# #4387: the job page says why it is in the fast lane, not user-jobs.d.
chk "job page gives the fast-lane reason" \
  "grep -q '^- Why the fast lane, not user-jobs.d' '$H'"
chk "job not in the slow lane user-jobs.d" \
  "! test -e '$D/modules/clock/user-jobs.d/journal-flag-waits.json'"
echo "passed $P, failed $F"
[ "$F" = 0 ]
