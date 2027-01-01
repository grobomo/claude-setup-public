#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# tools/worker-alarm: the time budget (#4836, RCA in wiki/rca).
# S=path overrides the script (mutation checks).
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"

printf '#!/bin/sh\nsleep 30\n' >"$T/slow-board"; chmod +x "$T/slow-board"
export ALARM_BOARD_CMD="$T/slow-board"
hb busy

echo "== slow board pull cannot eat the budget"
S0=$(date +%s)
ALARM_TOTAL_S=20 ALARM_DRIFT_S=2 run show
EL=$(( $(date +%s) - S0 ))
chk "B1 board stub 30 s, drift cap 2 s: run ends under 10 s" '[ "$EL" -lt 10 ]'
chk "B1b slow board: visible alarm names it" 'has "ALARM-BUDGET" && has "slow-board"'
chk "B1c alarm lists call timings" 'has "calls (s): slow-board=2"'
printf '#!/bin/sh\necho []\n' >"$T/fast-board"; chmod +x "$T/fast-board"
ALARM_BOARD_CMD="$T/fast-board" run show
chk "B2 normal run, fast board: no budget alarm" '! has "ALARM-BUDGET"'

echo "== a skipped check is a visible failure"
ALARM_TOTAL_S=0.1 ALARM_PRS_CMD="sleep 3" run
chk "B3 check: ALARM-BUDGET line names the skipped call" 'has "ALARM-BUDGET" && has "skipped: "'
chk "B4 check exits 1 (alarm due)" '[ "$RC" = 1 ]'
ALARM_TOTAL_S=0.1 ALARM_PRS_CMD="sleep 3" run show
chk "B5 show prints it too" 'has "ALARM-BUDGET"'
finish
