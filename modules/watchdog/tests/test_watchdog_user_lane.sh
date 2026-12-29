#!/bin/bash
# #3956: checks.d/user-lane with a fake systemctl.
# Usage: bash modules/watchdog/tests/test_watchdog_user_lane.sh
cd "$(dirname "$0")/../../.." || exit 1
C=${USER_LANE_CHECK:-modules/watchdog/checks.d/user-lane}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
fail=0
t() { if [ "$2" = "$3" ]; then echo "ok   $1"; else
  echo "FAIL $1 (got $3, want $2)"; fail=1; fi; }
printf '#!/bin/sh\n[ -n "$FAKE_FAIL" ] && exit 1\necho "$FAKE_OUT"\n' > "$T/sc"
chmod +x "$T/sc"
export SYSTEMCTL="$T/sc" WATCHDOG_LANE_USER=lane
run() { out=$(sh "$C" 2>&1); rc=$?; }
FAKE_OUT=$(date -d '3 min ago' '+%a %Y-%m-%d %H:%M:%S %Z') run
t "3 min: exit 0" 0 "$rc"
t "3 min: one line" 1 "$(echo "$out" | wc -l)"
FAKE_OUT=$(date -d '11 min ago' '+%a %Y-%m-%d %H:%M:%S %Z') run
t "11 min: exit 1" 1 "$rc"
t "11 min: names timer and age" 1 "$(echo "$out" | head -1 | grep -c 'cleanups.timer.* 11 min')"
FAKE_FAIL=1 run
t "no answer: exit 1" 1 "$rc"
t "no answer: says so" 1 "$(echo "$out" | head -1 | grep -c 'did not answer')"
FAKE_OUT=n/a run
t "never fired: exit 1" 1 "$rc"
WATCHDOG_LANE_USER='' run
t "unset: exit 0" 0 "$rc"
t "unset: skipped, one line" 1 "$(echo "$out" | grep -c 'skipped')"
exit $fail
