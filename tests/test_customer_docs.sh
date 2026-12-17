#!/usr/bin/env bash
# #1203: customer quickstart + terms page checks.
# Usage: bash tests/test_customer_docs.sh [QUICKSTART TERMS]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${1:-$D/wiki/howto/customer-quickstart.md}
T=${2:-$D/wiki/legal/terms-and-risks.md}
f=0
bad() { echo "FAIL $1"; f=1; }
# every command block line fits 38 columns
awk '/^```/{b=!b;next} b&&length>38{print "line " NR ": " $0; e=1} END{exit e}' "$Q" \
  || bad "code line over 38 columns"
# each step has Does, Check, Undo
n=$(grep -c '^### Step' "$Q")
[ "$n" -gt 0 ] || bad "no steps"
awk '/^### Step/{if(s&&!(d&&c&&u))print "FAIL step lacks Does/Check/Undo: " s; s=$0;d=c=u=0}
  /^## /{if(s&&!(d&&c&&u))print "FAIL step lacks Does/Check/Undo: " s; s=""}
  /^Does:/{d=1} /^Check:/{c=1} /^Undo:/{u=1}
  END{if(s&&!(d&&c&&u))print "FAIL step lacks Does/Check/Undo: " s}' "$Q" | grep . && f=1
grep -q '^## Uninstall' "$Q" || bad "no uninstall"
grep -q '^Draft. Not legal advice. Needs review by a lawyer before use with real customers.$' "$T" || bad "draft header"
grep -q '^Version: ' "$T" || bad "version line"
grep '^Data flow: ' "$Q" | sed 's/^Data flow: //; s/ (.*//' | while read -r d; do
  grep -qi -- "$d" "$T" || { echo "FAIL flow not in terms: $d"; exit 1; }
done || f=1
[ $f = 0 ] && echo "ok customer docs"
exit $f
