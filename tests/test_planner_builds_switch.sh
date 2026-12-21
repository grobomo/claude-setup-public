#!/bin/bash
# #1942: planner exits on switch builds=new/retired, acts on old
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
P=$T/plans; mkdir -p "$P" "$T/cutover"
printf 'Status: accepted 2026-12-17\n\n## Phases\n\n1. one\n' > "$P/a.md"
: > "$T/b"
run() {
  PLANS_DIR=$P PLANNER_BACKLOG=$T/b BACKLOG_LIST=$T/b \
    STANDING_STATE=$T/s STATE_DIR=$T PLANNER_WORKERS=9 \
    ROUTE_BOARD_CMD=echo python3 -I \
    "$D/modules/claude/role-agents/refill-backlog-from-plans.py" 2>&1
}
sw() { printf '%s\n' "$1" > "$T/cutover/builds"; }
for w in new retired; do
  sw $w; out=$(run)
  echo "$out" | grep -q "builds is new" && ok "$w: names switch" || no "$w: names switch"
  echo "$out" | grep -q "would add" && no "$w: files nothing" || ok "$w: files nothing"
done
sw old; out=$(run)
echo "$out" | grep -q "would add plan-a-1" && ok "old: acts" || no "old: acts"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$PBS_MUT" ]; then
  r=$("$M" modules/claude/role-agents/refill-backlog-from-plans.py 'if builds_is_new():' 'if False:' -- env PBS_MUT=1 bash tests/test_planner_builds_switch.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: guard caught" || no "mutation: guard caught"
fi
exit $fail
