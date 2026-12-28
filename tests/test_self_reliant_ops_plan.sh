#!/bin/bash
# Test for wiki/plans/self-reliant-ops.md (#3881): 8 phases, each with a
# Files and a Done-when line, an Index line, and the 6.15 link in the
# master plan. PLAN and MASTER can be overridden (mutation runs).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PLAN=${PLAN:-$D/wiki/plans/self-reliant-ops.md}
MASTER=${MASTER:-$D/wiki/plans/rebuild-master-plan.md}
fail=0
no() { echo "FAIL $1"; fail=1; }
grep -q '^<!-- Index: ' "$PLAN" || no "index line"
grep -q 'no step pushes\|No step pushes' "$PLAN" || no "rules: no pushes"
grep -q 'Pending approval' "$PLAN" || no "rules: Pending approval"
n=$(grep -c '^### Phase [0-9]' "$PLAN")
[ "$n" = 8 ] || no "8 phases (found $n)"
for i in 1 2 3 4 5 6 7 8; do
  b=$(awk -v h="### Phase $i:" 'index($0,h)==1{f=1;next} /^###? /{f=0} f' "$PLAN")
  printf '%s\n' "$b" | grep -q '^- Files: .' || no "phase $i Files line"
  printf '%s\n' "$b" | grep -q '^- Done when: .' || no "phase $i Done-when line"
done
grep -q '^### 6.15 ' "$MASTER" || no "6.15 heading"
grep -q 'wiki/plans/self-reliant-ops.md' "$MASTER" || no "6.15 link"
[ $fail = 0 ] && echo "ok   self-reliant-ops plan"
exit $fail
