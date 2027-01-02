#!/bin/bash
# tools/worker-alarm: a P0 label lookup skipped by our own run budget
# (#4537) is "unknown, next run": no OLD PR and no STUCK PR line for a
# non-P0 card. A real gh error still alerts (#4870, part of #1728).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/worker-alarm-lib.sh"
printf '#!/bin/sh\nsleep 2\necho none\n' >"$T/slow-lab"
printf '#!/bin/sh\necho boom >&2\nexit 1\n' >"$T/bad-lab"
chmod +x "$T/slow-lab" "$T/bad-lab"
prs() { printf '[{"number":813,"headRefName":"claude4/1067-x","createdAt":"%s","updatedAt":"%s"}]' \
  "$(iso $((NOW-$1*3600)))" "$(iso $((NOW-60)))" >"$T/prs.json"; }
stuck() { reset; hb busy
  sql "INSERT INTO routes VALUES($1,'claude2',$T0,0,'review','14',0,0)" \
      "INSERT INTO fixes VALUES('14',$1,2,1,0,'')"; }

echo "== OLD PR"
reset; hb busy; prs 9; echo '{"card": 9}' >"$STATE_DIR/P0"
ALARM_CARD_LABELS_CMD="$T/slow-lab" ALARM_TOTAL_S=0.5 run show
chk "P1 budget spent during label lookup: no OLD PR" '! has "OLD PR"'
chk "P1b the budget is still named" 'has "ALARM-BUDGET"'
ALARM_CARD_LABELS_CMD="$T/bad-lab" run show
chk "P2 real lookup error: OLD PR still alerts" 'has "OLD PR: #1067 PR 813"'
ALARM_CARD_LABELS_CMD="echo none" run show
chk "P3 lookup ok, non-P0: held, no OLD PR" '! has "OLD PR"'

echo "== STUCK PR"
echo '[]' >"$T/prs.json"
stuck 4; echo '{"card": 9}' >"$STATE_DIR/P0"; run show; NOW=$((T0+901)); hb busy
ALARM_CARD_LABELS_CMD="$T/slow-lab" ALARM_TOTAL_S=0.5 run show
chk "P4 budget spent: no STUCK PR, not held either" '! has "STUCK PR" && ! has "held by P0"'
stuck 4; echo '{"card": 9}' >"$STATE_DIR/P0"; run show; NOW=$((T0+901)); hb busy
ALARM_CARD_LABELS_CMD="$T/bad-lab" run show
chk "P5 real lookup error: STUCK PR still alerts" 'has "STUCK PR: #4 14"'
finish
