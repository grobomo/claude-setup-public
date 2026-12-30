#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2016,SC1091  # rc is read inside eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4292: assign-worker removes the manager label from a user card and
# still refuses a manager card; show-session-facts lists assigned+manager.
# Usage: bash tests/test_assign_worker_user_card_manager_label.sh
# AW=path overrides assign-worker (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
AW=${AW:-$D/tools/assign-worker}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0; OUT=
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/st"
printf '#!/bin/sh\necho "$LABELS"\n' >"$T/lab"
printf "#!/bin/sh\necho \"relabel \$*\" >>%s/calls\n" "$T" >"$T/rel"
printf "#!/bin/sh\necho \"note \$*\" >>%s/calls\n" "$T" >"$T/note"
chmod +x "$T/lab" "$T/rel" "$T/note"
export STATE_DIR=$T/st ASSIGN_LABELS_CMD=$T/lab ASSIGN_LABEL_CMD=true \
  ASSIGN_RELABEL_CMD=$T/rel ASSIGN_NOTE_CMD=$T/note
# a user card: manager, no by-claude
OUT=$(LABELS=$'manager\nbug' "$AW" claude6 1199 2>&1); rc=$?
chk "user card with manager: assigned" '[ $rc -eq 0 ] && [ "$(cat "$T/st/ASSIGN/claude6")" = 1199 ]'
chk "user card: label removed once" '[ "$(grep -c "^relabel relabel 1199" "$T/calls")" = 1 ]'
chk "user card: one note" '[ "$(grep -c "^note 1199" "$T/calls")" = 1 ]'
# a manager card: manager + by-claude
rm -f "$T/calls"
OUT=$(LABELS=$'manager\nby-claude' "$AW" claude7 55 2>&1); rc=$?
chk "manager card: refused" '[ $rc -eq 1 ] && [ ! -e "$T/st/ASSIGN/claude7" ]'
chk "manager card: nothing relabelled or noted" '[ ! -e "$T/calls" ]'
# a worker card: untouched
OUT=$(LABELS=worker-ok "$AW" claude8 56 2>&1); rc=$?
chk "worker card: assigned, no relabel" '[ $rc -eq 0 ] && [ ! -e "$T/calls" ]'
# relabel fails: refuse
printf '#!/bin/sh\nexit 1\n' >"$T/rel"
OUT=$(LABELS=manager "$AW" claude9 77 2>&1); rc=$?
chk "relabel failure: refused, not assigned" '[ $rc -eq 1 ] && [ ! -e "$T/st/ASSIGN/claude9" ]'
# show-session-facts
mkdir -p "$T/p" "$T/h"
echo '{"items":[{"number":1199,"state":"OPEN","labels":["manager"]},{"number":56,"state":"OPEN","labels":["worker-ok"]},{"number":9,"state":"OPEN","labels":["manager"]}]}' >"$T/c.json"
OUT=$(SESSION_HEADLESS=0 BOARD_CARDS_CACHE=$T/c.json PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' PLANNER_FACTS='' SECRETARY_CMD='' BOARD_CMD='' GROUP_STATUS_CMD='' AFTER_DEPLOY_CMD='' STATE_DIR=$T/st HOME=$T/h PROJECT_DIR=$T/p SYSTEMCTL_CMD=true sh "$D/modules/claude/continuous-work/show-session-facts.sh" </dev/null 2>&1)
chk "facts: assigned manager card listed" '[[ $OUT == *"assigned card #1199 has the manager label: tools/route-act relabel 1199"* ]]'
chk "facts: worker-ok and unassigned manager cards not listed" '[[ $OUT != *"assigned card #56"* && $OUT != *"assigned card #9 "* ]]'
echo "pass=$P fail=$F"; [ $F -eq 0 ]
