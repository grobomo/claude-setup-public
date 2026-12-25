#!/bin/bash
# tools/worker-alarm -> master-log: alarm.fired / alarm.cleared (#2899).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"
ML=$(cd "$(dirname "$0")/.." && pwd)/tools/master-log
export MASTER_LOG_CMD=$ML MASTER_LOG_DIR=$T/ml
J=$MASTER_LOG_DIR/master.jsonl
reset; rm -rf "$MASTER_LOG_DIR"
run                      # no heartbeat: ROUTER DEAD fires
chk "M1 alarm printed" 'has "ROUTER DEAD"'
chk "M2 one fired line, part alarms, level 2" \
  '[ "$(grep -c alarm.fired "$J")" = 1 ] && grep alarm.fired "$J" | grep -q "\"alarms\"" && grep alarm.fired "$J" | grep -q "\"level\": *2"'
NOW=$((NOW+60)); run     # still firing, repeat not due: no 2nd line
chk "M3 no second fired line" '[ "$(grep -c alarm.fired "$J")" = 1 ]'
chk "M3b no open line yet" '[ "$(grep -c alarm.open "$J")" = 0 ]'
NOW=$((NOW+1800)); run   # repeat gap passed: one alarm.open
chk "M3c one open line, level 2" \
  '[ "$(grep -c alarm.open "$J")" = 1 ] && grep alarm.open "$J" | grep -q "\"level\": *2" && [ "$(grep -c alarm.fired "$J")" = 1 ]'
NOW=$((NOW+1800)); run show   # show writes nothing
chk "M3d show writes no line" '[ "$(wc -l <"$J")" = 2 ]'
hb busy "" 0; run        # heartbeat fresh: alarm clears
chk "M4 one cleared line, level 1" \
  '[ "$(grep -c alarm.cleared "$J")" = 1 ] && grep alarm.cleared "$J" | grep -q "\"level\": *1"'
chk "M5 3 lines total" '[ "$(wc -l <"$J")" = 3 ]'
run
chk "M6 no repeat of cleared" '[ "$(grep -c alarm.cleared "$J")" = 1 ]'
reset; MASTER_LOG_CMD=/nonexistent run
chk "M7 missing master-log: alarm still printed, rc 1" 'has "ROUTER DEAD" && [ "$RC" = 1 ]'
printf '#!/bin/sh\nexit 3\n' >"$T/bad"; chmod +x "$T/bad"
reset; MASTER_LOG_CMD=$T/bad run
chk "M8 failing master-log: alarm still printed, rc 1" 'has "ROUTER DEAD" && [ "$RC" = 1 ]'
finish
