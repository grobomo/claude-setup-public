#!/bin/bash
# tools/worker-alarm OLD PR under a P0 (#4717, RCA p0-skip-hides-manager-ok-wait):
# #1838 skips a non-P0 card's PR because the router holds its fix. It must not
# skip a PR that waits on the manager's OK (protected path) or that an open P0
# card's After: line names: the P0 holds neither step.
# shellcheck disable=SC2016,SC2034,SC2119  # eval strings; run takes no args
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
. "$(dirname "$0")/worker-alarm-lib.sh"
prs() { printf '[{"number":%s,"headRefName":"%s","createdAt":"%s","updatedAt":"%s"}]' \
  "$1" "$2" "$(iso $((NOW-$3*3600)))" "$(iso $((NOW-60)))" >"$T/prs.json"; }
printf '#!/bin/sh\necho bug\n' >"$T/lab-plain"; chmod +x "$T/lab-plain"
export ALARM_CARD_LABELS_CMD="$T/lab-plain"
p0() { echo '{"card": 9}' >"$STATE_DIR/P0"; }
echo "== OLD PR under P0 waits on the manager (#4717)"
# M1 protected PR, no .ok, 13 h, P0 on: alert
reset; hb busy; prs 3980 claude4/3260-x 13; p0
printf '#!/bin/sh\necho tools/board\n' >"$T/pr-files"
run
chk "M1 protected PR, no OK, under P0: alert" 'has "OLD PR: #3260 PR 3980 open 13 h"'
# M2 named in a P0 card After: line: alert
reset; hb busy; prs 3981 claude4/3261-x 13; p0
printf '#!/bin/sh\necho wiki/notes.md\n' >"$T/pr-files"
printf '#!/bin/sh\nprintf "Title\\nAfter: #3000 merged, PR 3981 merged\\n"\n' >"$T/p0-after"
run
chk "M2 PR named in a P0 After: line: alert" 'has "OLD PR: #3261 PR 3981 open 13 h"'
# M3 plain worker PR, not named: silent (#1838 kept)
reset; hb busy; prs 3982 claude4/3262-x 13; p0
printf '#!/bin/sh\nprintf "After: PR 1 merged\\nPR 3982 is not an After line\\n"\n' >"$T/p0-after"
run
chk "M3 plain non-P0 PR: no alert" '! has "OLD PR"'
# M4 lookups fail: alert (fail closed)
reset; hb busy; prs 3982 claude4/3262-x 13; p0
printf '#!/bin/sh\nexit 1\n' >"$T/p0-after"
run
chk "M4 After: lookup fails: alert" 'has "OLD PR: #3262 PR 3982"'
printf '#!/bin/sh\ntrue\n' >"$T/p0-after"
reset; hb busy; prs 3982 claude4/3262-x 13; p0
printf '#!/bin/sh\nexit 1\n' >"$T/pr-files"
run
chk "M5 PR files lookup fails: alert" 'has "OLD PR: #3262 PR 3982"'
# M6 protected PR with an OK: unchanged (approved waits in the merge queue)
reset; hb busy; prs 3980 claude4/3260-x 13; p0
printf '#!/bin/sh\necho tools/board\n' >"$T/pr-files"
echo '[{"number":3980,"headRefName":"claude4/3260-x","headRefOid":"aaaaaaaaaaaabbbb","createdAt":"'"$(iso $((NOW-13*3600)))"'"}]' >"$T/prs.json"
touch "$REVIEW_DIR/pr-3980-aaaaaaaaaaaa.ok"
run
chk "M6 protected PR with OK: not a no-ok alert" '! has "reason no-ok"'
finish
