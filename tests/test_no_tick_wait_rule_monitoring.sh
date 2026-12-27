#!/usr/bin/env bash
# Keeps the 15-min tick wait rule out of two monitoring READMEs (decision 0247, #3552).
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
bad() { echo "FAIL: $*"; fail=1; }
for f in cleanups scheduled-jobs; do
  p="modules/monitoring/$f/README.md"
  n=$(grep -c '0247.*others wait on.*1-min lane.*on an event' "$p")
  [ "$n" = 1 ] || bad "$p has $n 0247 pacing lines, want 1"
  grep -q 'within one tick' "$p" && bad "$p holds 'within one tick'"
  grep -q 'up to 15 min later' "$p" && bad "$p holds 'up to 15 min later'"
done
[ "$fail" = 0 ] && echo "PASS: 0247 pacing line in both monitoring READMEs"
exit "$fail"
