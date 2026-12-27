#!/usr/bin/env bash
# Keeps the 15-min tick wait rule out of four howto pages (decision 0247, #3537).
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
bad() { echo "FAIL: $*"; fail=1; }
grep -q 'inside one 15 min tick' wiki/howto/cutover-replies-pair.md && bad "cutover-replies-pair.md holds 'inside one 15 min tick'"
grep -q 'within one tick' wiki/howto/move-a-role-pair.md && bad "move-a-role-pair.md holds 'within one tick'"
for f in cutover-replies-pair move-a-role-pair flow-line error-ticks; do
  grep -q '0247' "wiki/howto/$f.md" || bad "$f.md does not name decision 0247"
done
[ "$fail" = 0 ] && echo "PASS: no tick wait rule in the four howtos"
exit "$fail"
