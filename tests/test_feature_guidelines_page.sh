#!/bin/bash
# Checks the feature guidelines page (#3992). PAGE may be overridden
# so a mutation test can use a damaged copy.
cd "$(dirname "$0")/.." || exit 1
P=${PAGE:-wiki/howto/feature-development-guidelines.md}
f=0
bad() { echo "FAIL: $1"; f=1; }
[ -f "$P" ] || { echo "FAIL: no $P"; exit 1; }
grep -q '^<!-- Index: ' "$P" || bad "no Index line"
for c in stat counts tests mutation ascii width lesson source size; do
  grep -q "^- $c:" "$P" || bad "check $c not named"
done
grep -q 'feature-development-guidelines.md' \
  wiki/howto/how-worker-flow-works.md || bad "flow page has no link"
[ $f = 0 ] && echo "ok"
exit $f
