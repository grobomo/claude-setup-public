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
[ "$(grep -c '^## [0-9]\. ' "$P")" = 7 ] || bad "not seven numbered questions"
# #4538: question 7 Now: line names the consent page
awk '/^## 7\. /{b=1;next} /^## /{b=0} b&&/^Now: /&&/assisted-setup-consent\.md/{ok=1} END{exit !ok}' "$P" || bad "question 7 Now: does not name assisted-setup-consent.md"
# each question has exactly one Now and one Decide
awk 'function chk(){if(s&&!(n==1&&d==1))print "FAIL " s ": Now=" n " Decide=" d}
  /^## /{chk(); s=$0; n=d=0; if($0!~/^## [0-9]\. /)s=""}
  s&&/^Now: /{n++} s&&/^Decide: /{d++}
  END{chk()}' "$P" | grep . && f=1
awk '/^## Sources/{b=1;next} /^## /{b=0} b&&/https?:\/\//{c++} END{exit c<2}' "$P" || bad "Sources needs 2 links"
grep -q 'github.com' "$P" && bad "full github URL"
LC_ALL=C grep -nP '[^\x00-\x7F]' "$P" && bad "non-ASCII"
grep -nE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' "$P" && bad "IP address"
T=$(dirname "$P")/terms-and-risks.md
# #3704: a terms-and-risks.md part quoted on a Now: line must be a ## heading there
grep '^Now: ' "$P" | grep -oE '(part|and) "[A-Z][^"]*"' | sed -E 's/^(part|and) "(.*)"$/\2/' | while IFS= read -r h; do
  grep -qxF "## $h" "$T" || echo "FAIL Now: names part '$h', not a heading of terms-and-risks.md"
done | grep . && f=1
if grep -q '^## What we keep$' "$T"; then
  grep '^Now: ' "$P" | grep -qi 'no retention period' && bad "Now: says no retention period but terms-and-risks.md has What we keep"
fi
# mutant case: a copy naming a part that is no heading must fail (not for the mutant run itself)
if [ -z "${LB_MUTANT:-}" ]; then
  M=$(mktemp -d); trap 'rm -rf "$M"' EXIT; cp "$T" "$M/"
  sed 's/part "What we keep"/part "What we store"/' "$P" > "$M/lawyer-brief.md"
  LB_MUTANT=1 bash "$0" "$M/lawyer-brief.md" >/dev/null 2>&1 && bad "mutant page (bad part name) passed"
  # #4538: a copy whose question 7 Now: lacks the consent page name must fail
  sed '/^## 7\. /,/^## Sources/s/assisted-setup-consent\.md says/the consent page says/' "$P" > "$M/lawyer-brief.md"
  LB_MUTANT=1 bash "$0" "$M/lawyer-brief.md" >/dev/null 2>&1 && bad "mutant page (no consent name in Q7) passed"
fi
[ $f = 0 ] && echo "ok lawyer brief"
exit $f
