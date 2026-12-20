#!/bin/bash
# shellcheck disable=SC2034,SC2016  # vars are read in eval'd check strings
# #870: router and route-start share worker_card.held_back: a card
# the router offers, route-start starts; manager/blocked: neither.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
printf '#!/bin/bash\ncase "$1 $2" in\n  "api user") echo owner ;;\n  "api repos/o/r/issues/7/events?per_page=100") ;;\n  "issue view") cat "%s/issue.json" ;;\n  *) exit 1 ;;\nesac\n' "$T" > "$T/bin/gh"
chmod +x "$T/bin/gh"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
export GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD="" \
  ROUTE_PROMPT_ONLY=1 ROUTE_OUT=$T/ro ROUTE_OWNER=owner STATE_DIR=$T/st \
  SECRETARY_DB=$T/none.db
# card LABELS COMMENTS: write the fake issue
card() { printf '{"state":"OPEN","title":"t","body":"b","labels":[%s],"comments":[%s]}' "$1" "$2" > "$T/issue.json"; }
rs() { python3 -I "$ROOT/tools/route-start" claude2 7 2>&1; }
offered() { python3 -I -c "
import sys,importlib.machinery as m,importlib.util as u
sys.path.insert(0,'$ROOT/tools')
l=m.SourceFileLoader('r','$ROOT/tools/route-cards-to-workers')
s=u.spec_from_loader('r',l); r=u.module_from_spec(s); l.exec_module(r)
print(r.for_workers({'labels':sys.argv[1:]}))" "$@"; }
PL='{"author":{"login":"owner"},"body":"[claude] Plan: do it"}'

card "" "$PL"; out=$(rs); rc=$?
check "A1 no labels + Plan: starts" '[ $rc = 0 ] && grep -q "DATA-" <<<"$out"'
check "A1r router offers no-label card" '[ "$(offered)" = True ]'
card "" ""; out=$(rs); rc=$?
check "A2 no labels, no Plan: starts (0050 own plan)" '[ $rc = 0 ] && grep -q "no plan yet" <<<"$out"'
card '{"name":"manager"}' "$PL"; out=$(rs); rc=$?
check "A3 manager label: refused, rc 2" '[ $rc = 2 ] && grep -q "manager label" <<<"$out"'
check "A3r router never offers manager card" '[ "$(offered manager)" = False ]'
card '{"name":"blocked"}' "$PL"; out=$(rs); rc=$?
check "A4 blocked label: refused, rc 2" '[ $rc = 2 ] && grep -q "blocked label" <<<"$out"'
card '{"name":"worker-ok"}' "$PL"; out=$(rs); rc=$?
check "A5 worker-ok still starts" '[ $rc = 0 ]'
# #1210: a deploy card starts only on DEPLOY_WORKER
# Board stub: the live wiki/processes/deploy.md is Single, so
# route-start reads the board for deploy cards (#1243).
printf '#!/bin/bash\necho "ttl=$BOARD_CARDS_TTL" >"%s/bl"\n[ -e "%s/bfail" ] && exit 1\ncat "%s/board.json"\n' "$T" "$T" "$T" >"$T/bin/board"
chmod +x "$T/bin/board"
export ROUTE_START_BOARD_CMD=$T/bin/board
echo '[{"number":9,"status":"Done","state":"OPEN","labels":["deploy"]}]' >"$T/board.json"
card '{"name":"deploy"}' "$PL"; out=$(DEPLOY_WORKER=claude3 rs); rc=$?
check "A6 deploy card, other worker: refused" '[ $rc = 2 ] && grep -q "only for claude3" <<<"$out"'
out=$(DEPLOY_WORKER=claude2 rs); rc=$?
check "A7 deploy card, deploy worker: starts" '[ $rc = 0 ]'
out=$(rs); rc=$?
check "A8 deploy card, unset: starts" '[ $rc = 0 ]'
echo '[{"number":9,"status":"Now","state":"OPEN","labels":["deploy"]}]' >"$T/board.json"
out=$(rs); rc=$?
check "A9 live deploy.md: other deploy in Now -> rc 4" '[ $rc = 4 ] && grep -q "is Single" <<<"$out"'
# #1243: Single re-checked at start from a fresh board read
mkdir -p "$T/pr/wiki/processes"
printf '# Process: deploy\nVersion: 1\nUse when: x\nSingle: yes\nFirst: yes\n## Steps\n1. Do.\n## Helpers\n## Limits\n## Evidence\n## Done when\n- done\n' >"$T/pr/wiki/processes/deploy.md"
export PROCESS_ROOT=$T/pr ROUTE_START_BOARD_CMD=$T/bin/board
card '{"name":"deploy"}' "$PL"
echo '[{"number":9,"status":"Now","state":"OPEN","labels":["deploy"]}]' >"$T/board.json"
out=$(rs); rc=$?
check "S1 race: other deploy card in Now -> waits, rc 4" '[ $rc = 4 ] && grep -q "is Single" <<<"$out" && grep -q "ttl=0" "$T/bl"'
echo '[{"number":7,"status":"Now","state":"OPEN","labels":["deploy"]},{"number":9,"status":"Done","state":"OPEN","labels":["deploy"]}]' >"$T/board.json"
out=$(rs); rc=$?
check "S2 only itself in Now: starts" '[ $rc = 0 ]'
touch "$T/bfail"; out=$(rs); rc=$?
check "S3 board read fails: waits (rc 4)" '[ $rc = 4 ] && grep -q "board read failed" <<<"$out"'
rm -f "$T/bfail"; card '{"name":"worker-ok"}' "$PL"; rm -f "$T/bl"; out=$(rs); rc=$?
check "S4 no process label: no board read" '[ $rc = 0 ] && [ ! -e "$T/bl" ]'
unset PROCESS_ROOT ROUTE_START_BOARD_CMD
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
