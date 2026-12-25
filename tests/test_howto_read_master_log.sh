#!/bin/bash
# Test wiki/howto/read-master-log.md (#2904): Index line, commands exist, no IP or hostname.
cd "$(dirname "$0")/.." || exit 1
P=wiki/howto/read-master-log.md
f=0
bad() { echo "FAIL: $*"; f=1; }
grep -q '^<!-- Index: ' "$P" || bad "no Index line"
head -4 "$P" | grep -q '^<!-- Index: ' || bad "Index line not near top"
for c in tools/master-log tools/master-log-baseline tools/pain-raise modules/pain/master-log-rules; do
  grep -q "$c" "$P" || bad "page does not name $c"
  [ -e "$c" ] || bad "missing $c"
done
for w in $(grep -o 'tools/[a-z0-9-]*\|tests/[a-z_]*\.sh' "$P" | sort -u); do
  [ -e "$w" ] || bad "named but missing: $w"
done
grep -Eq '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' "$P" && bad "IP address"
grep -Eiq '[a-z0-9-]+\.(com|net|org|io|local|lan|internal)\b' "$P" && bad "hostname"
LC_ALL=C grep -q '[^ -~]' "$P" && bad "non-ASCII"
[ "$f" = 0 ] && echo "ok" || exit 1
