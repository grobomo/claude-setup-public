#!/usr/bin/env bash
# #3621: lawyer brief page checks.
# Usage: bash tests/test_lawyer_brief_doc.sh [PAGE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
P=${1:-$D/wiki/legal/lawyer-brief.md}
f=0
bad() { echo "FAIL $1"; f=1; }
grep -q '^<!-- Index: ' "$P" || bad "no Index line"
head -8 "$P" | grep -q '^Draft. Not legal advice. Needs review by a lawyer before use with real customers.$' || bad "draft header not near top"
[ "$(grep -c '^## [0-9]\. ' "$P")" = 6 ] || bad "not six numbered questions"
# each question has exactly one Now and one Decide
awk 'function chk(){if(s&&!(n==1&&d==1))print "FAIL " s ": Now=" n " Decide=" d}
  /^## /{chk(); s=$0; n=d=0; if($0!~/^## [0-9]\. /)s=""}
  s&&/^Now: /{n++} s&&/^Decide: /{d++}
  END{chk()}' "$P" | grep . && f=1
awk '/^## Sources/{b=1;next} /^## /{b=0} b&&/https?:\/\//{c++} END{exit c<2}' "$P" || bad "Sources needs 2 links"
grep -q 'github.com' "$P" && bad "full github URL"
LC_ALL=C grep -nP '[^\x00-\x7F]' "$P" && bad "non-ASCII"
grep -nE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' "$P" && bad "IP address"
[ $f = 0 ] && echo "ok lawyer brief"
exit $f
