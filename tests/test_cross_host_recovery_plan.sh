#!/bin/bash
# #3882: the cross-host plan has 9 phases, each with Files and
# Done-when lines, the two-alert rule, and a link from phase 8.
D=$(cd "$(dirname "$0")/.." && pwd)
P=${PLAN:-$D/wiki/plans/cross-host-recovery.md}
L=${PHASE8:-$D/wiki/plans/rebuild-phase-8.md}
fail=0
no() { echo "FAIL $1"; fail=1; }
ok() { echo "ok   $1"; }
head -3 "$P" | grep -q '^<!-- Index:' && ok index || no "Index line"
grep -qi 'only two alert classes' "$P" && ok rule || no "two-class rule"
for n in 1 2 3 4 5 6 7 8 9; do
  b=$(awk -v n="$n" '$0 ~ "^"n"\\. \\*\\*"{f=1;print;next} f&&/^[0-9]+\. /{exit} f' "$P")
  [ -n "$b" ] || { no "phase $n missing"; continue; }
  echo "$b" | grep -q '^   - Files: .' || no "phase $n has no Files line"
  echo "$b" | grep -q '^   - Done when: .' || no "phase $n has no Done-when line"
done
grep -q 'cross-host-recovery.md' "$L" && ok link || no "phase 8 link missing"
[ $fail -eq 0 ] && echo "all ok"
exit $fail
