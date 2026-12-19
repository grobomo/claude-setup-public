#!/bin/bash
# #1443: which plan Status words feed the planner's backlog
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
P=$T/plans; mkdir -p "$P"
ph='\n\n## Phases\n\n1. one (built: #1)\n2. two\n'
mk() { printf "Status: %s$ph" "$2" > "$P/$1.md"; }
mk rev 'reviewed 2026-12-18 (fresh subagent)'
mk acc 'accepted 2026-12-17'
mk drrev 'draft 2026-12-17, rewritten after a fresh-subagent review'
mk draft 'draft 2026-12-17'
mk gate 'reviewed; phases 1-2 start only if phase 0 says so'
mk park 'parked: later'
mk prop 'proposed 2026-12-17, fresh-subagent review done'
mk unprop 'proposed 2026-12-17'
: > "$T/b"
out=$(PLANS_DIR=$P PLANNER_BACKLOG=$T/b BACKLOG_LIST=$T/b \
  STANDING_STATE=$T/s STATE_DIR=$T PLANNER_WORKERS=9 \
  ROUTE_BOARD_CMD=echo python3 -I \
  "$D/modules/claude/role-agents/refill-backlog-from-plans.py" 2>&1)
has() { echo "$out" | grep -q "would add plan-$1-2"; }
for n in rev acc drrev prop; do
  has $n && ok "$n -> entry" || no "$n -> entry"
done
for n in draft gate park unprop; do
  has $n && no "$n -> none" || ok "$n -> none"
done
echo "$out" | grep -q "skip gate.md: Status says 'start only if'" && ok "gate reason logged" || no "gate reason logged"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$RBP_MUT" ]; then
  r=$("$M" modules/claude/role-agents/refill-backlog-from-plans.py '("draft", "proposed")' '("draft",)' -- env RBP_MUT=1 bash tests/test_refill_backlog_from_plans.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: OPEN set caught" || no "mutation: OPEN set caught"
fi
exit $fail
