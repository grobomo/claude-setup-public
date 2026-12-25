#!/bin/bash
# Test wiki/howto/add-a-master-log-part.md and the plan rules (#2954).
cd "$(dirname "$0")/.." || exit 1
P=wiki/howto/add-a-master-log-part.md
M=wiki/plans/master-log.md
f=0
bad() { echo "FAIL: $*"; f=1; }
head -4 "$P" | grep -q '^<!-- Index: ' || bad "no Index line near top"
while read -r w; do
  [ -e "$w" ] || bad "named but missing: $w"
done < <(grep -o 'tools/[a-z0-9-]*\|tests/[a-z_]*\.sh' "$P" | grep -v '^tools/local-tests$' | sort -u)
grep -q 'read-master-log.md' "$P" || bad "no link to read-master-log.md"
grep -q 'add-a-master-log-part.md' "$M" || bad "plan does not link the how-to"
grep -q '^## Logging rules for every part' "$M" || bad "plan has no logging rules"
grep -q 'guard.part-silent' "$M" || bad "plan has no later check"
LC_ALL=C grep -q '[^ -~]' "$P" && bad "non-ASCII"
[ "$f" = 0 ] && echo "ok" || exit 1
