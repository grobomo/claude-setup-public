#!/bin/bash
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
export SESSION_HEADLESS=0
# The session-facts hook alarms when the digest is stale (#1153).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
F=$HERE/../../continuous-work/show-session-facts.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
printf '#!/bin/sh\nexit 0\n' > "$T/sc-on"; printf '#!/bin/sh\nexit 1\n' > "$T/sc-off"
# on for one unit only: $4 of "--user is-enabled -q UNIT"
printf '#!/bin/sh\n[ "$4" = weekly-report.timer ]\n' > "$T/sc-new"
printf '#!/bin/sh\n[ "$4" = major-digest.timer ]\n' > "$T/sc-old"
chmod +x "$T/sc-on" "$T/sc-off" "$T/sc-new" "$T/sc-old"
run() { STATE_DIR=$T/st PROJECT_DIR=$T PACE_CMD="" MEMHOGS_CMD="" BOARD_CMD=true WEEKLY_REPORT_ENABLE_DIR=$T/on \
  SYSTEMCTL_CMD=$1 sh "$F" </dev/null 2>&1; }
mkdir -p "$T/st" "$T/on"; : > "$T/on/major-digest"
check "1 timer on, never ran -> alarm" '[[ "$(run $T/sc-on)" == *"ALARM: major digest timer is on but never"* ]]'
touch "$T/st/major-digest-ok"
check "2 fresh success -> no alarm" '[[ "$(run $T/sc-on)" != *"major digest"* ]]'
touch -d "14 hours ago" "$T/st/major-digest-ok"
check "3 14 h old -> alarm" '[[ "$(run $T/sc-on)" == *"major digest last ran 14 h ago"* ]]'
touch -d "12 hours ago" "$T/st/major-digest-ok"
check "4 12 h old -> no alarm" '[[ "$(run $T/sc-on)" != *"major digest"* ]]'
touch -d "20 hours ago" "$T/st/major-digest-ok"
check "5 timer not installed -> no alarm" '[[ "$(run $T/sc-off)" != *"major digest"* ]]'
rm "$T/on/major-digest"
check "6 job off in weekly-report -> no alarm (#1864)" '[[ "$(run $T/sc-new)" != *"major digest"* ]]'
check "7 old timer on, job off (pre switch-over) -> alarm" '[[ "$(run $T/sc-old)" == *"major digest last ran 20 h ago"* ]]'
: > "$T/on/major-digest"
check "8 job on, weekly-report.timer on -> alarm" '[[ "$(run $T/sc-new)" == *"major digest last ran 20 h ago"* ]]'
[ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
