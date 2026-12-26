#!/usr/bin/env bash
# Checks the pain canary audit rules
# draft (#3196, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
F=${1:-modules/pain/scorer/pain-canary.rules}
fail=0
bad() { echo "FAIL: $1"; fail=1; }
[ -f "$F" ] || { echo "FAIL: no $F"; exit 1; }
P=/home/MAINUSER/.pain-score.json
for a in b64 b32; do
  want="-a always,exit -F arch=$a"
  want="$want -F path=$P -F perm=rwa"
  want="$want -F auid>=1000"
  want="$want -F auid!=unset -k pain-canary"
  n=$(grep -cxF -- "$want" "$F")
  [ "$n" = 1 ] || bad "$a line count $n"
done
r=$(grep -v '^#' "$F" | grep -cv '^$')
[ "$r" = 2 ] || bad "rule lines $r, want 2"
k=$(grep -c -- '-k pain-canary$' "$F")
[ "$k" = 2 ] || bad "key pain-canary $k"
u=$(grep -o 'auid!=unset' "$F" | wc -l)
[ "$u" = 2 ] || bad "auid!=unset $u"
grep -qi never "$F" && bad "has never"
grep -q -- '^-w' "$F" && bad "has -w"
LC_ALL=C grep -q '[^ -~]' "$F" &&
  bad "non-ASCII"
head -1 "$F" | grep -q 'DRAFT, not installed' ||
  bad "no DRAFT header"
c=$(grep '^#' "$F" | awk 'length>38' | wc -l)
[ "$c" = 0 ] || bad "comment over 38"
[ "$fail" = 0 ] && echo "PASS: $F"
exit "$fail"
