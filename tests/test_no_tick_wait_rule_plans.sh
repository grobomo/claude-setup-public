#!/usr/bin/env bash
# Keeps the 15-min tick wait rule out of three plan pages (decision 0247, #3538).
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
bad() { echo "FAIL: $*"; fail=1; }
p=wiki/plans
grep -q 'one tick (15 min)' $p/auto-p0-cards.md && bad "auto-p0-cards.md holds 'one tick (15 min)'"
grep -q '15 min window' $p/auto-p0-cards.md && bad "auto-p0-cards.md holds '15 min window'"
grep -q 'within one tick' $p/rebuild-phase-5.md && bad "rebuild-phase-5.md holds 'within one tick'"
grep -q 'tick wait' $p/merge-throughput.md && bad "merge-throughput.md holds 'tick wait'"
for f in auto-p0-cards rebuild-phase-5 merge-throughput; do
  grep -q '0247' "$p/$f.md" || bad "$f.md does not name decision 0247"
done
[ "$fail" = 0 ] && echo "PASS: no tick wait rule in the three plans"
exit "$fail"
