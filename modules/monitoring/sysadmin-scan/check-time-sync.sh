#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-time-sync.sh: the clock is synchronised.
# Env: SCAN_TIME_CMD (default "timedatectl show -p NTPSynchronized --value")
CHECK=time-sync; . "$(dirname "$0")/lib.sh"
v=$(${SCAN_TIME_CMD:-timedatectl show -p NTPSynchronized --value} 2>/dev/null) || exit 0
[ "$v" = yes ] || finding "clock not synchronised (NTPSynchronized=$v)"
exit 0
