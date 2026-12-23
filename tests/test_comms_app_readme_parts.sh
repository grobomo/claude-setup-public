#!/bin/bash
# #2422: modules/comms-app/README.md names every tracked
# top-level part as a bullet head (`NAME` before the first
# colon of a "- " line), and names no stale file.
# README overrides the file (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
rd=${README:-$D/modules/comms-app/README.md}
fail=0
heads=$(grep '^- `' "$rd" | sed 's/^- `\([^`]*\)`.*/\1/')
parts=$(git -C "$D" ls-files modules/comms-app | sed 's|^modules/comms-app/||' | awk -F/ '{print ($2!=""?$1"/":$1)}' | sort -u)
for n in $parts; do
  echo "$heads" | grep -qxF -- "$n" || { echo "FAIL: no bullet for $n"; fail=1; }
done
for h in $heads; do
  echo "$parts" | grep -qxF -- "$h" || { echo "FAIL: stale bullet $h"; fail=1; }
done
[ $fail = 0 ] && echo "ok: comms-app README names every part"
exit $fail
