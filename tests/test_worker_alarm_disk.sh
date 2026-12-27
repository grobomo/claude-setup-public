#!/bin/bash
# tools/worker-alarm: DISK alarm for a remote host (#3410).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"
export ROUTE_HOST_STATS_DIR=$T/hs
hs() { mkdir -p "$T/hs"; printf '{"label":"%s","time":%s,"disk":%s}' "$1" "${3:-$NOW}" "$2" >"$T/hs/$1.json"; }
echo "== disk alarm (#3410)"
reset; rm -rf "$T/hs"; hb busy; hs VPS2 97; hs VPS3 80; run show
chk "D1 97 host named" 'has "VPS2 DISK: root disk 97%"'
chk "D2 80 host quiet, one line" '! has VPS3 && [ "$(grep -c DISK <<<"$OUT")" = 1 ]'
reset; rm -rf "$T/hs"; hb busy; hs VPS2 90; run show
chk "D3 exactly 90 alarms" 'has "VPS2 DISK"'
reset; rm -rf "$T/hs"; hb busy; hs VPS2 97 $((NOW-7200)); run show
chk "D4 stale file quiet" '! has DISK'
reset; rm -rf "$T/hs"; hb busy; hs VPS2 85; ALARM_DISK_PCT=80 run show
chk "D5 env limit" 'has "VPS2 DISK"'
finish
