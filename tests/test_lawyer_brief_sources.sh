#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4553: every reddit.com line of the Sources part of the lawyer brief is
# marked opinion and names a question number that is a numbered heading.
# Usage: bash tests/test_lawyer_brief_sources.sh [PAGE]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
P=${1:-$D/wiki/legal/lawyer-brief.md}
f=0
bad() { echo "FAIL $1"; f=1; }
L=$(awk '/^## Sources/{b=1;next} /^## /{b=0} b&&/reddit\.com/' "$P")
[ -n "$L" ] || bad "no reddit.com line in Sources"
while IFS= read -r l; do
  [ -n "$l" ] || continue
  echo "$l" | grep -qi 'opinion' || bad "reddit line lacks the word opinion: $l"
  n=$(echo "$l" | grep -oiE 'question [0-9]+' | head -1 | grep -oE '[0-9]+')
  if [ -z "$n" ]; then bad "reddit line names no question number: $l"
  else grep -q "^## $n\. " "$P" || bad "question $n is not a heading: $l"; fi
done <<< "$L"
if [ -z "${LB_MUTANT:-}" ]; then
  M=$(mktemp -d); trap 'rm -rf "$M"' EXIT
  sed '/reddit\.com\/r\/msp/s/Opinion/Note/' "$P" > "$M/a.md"
  LB_MUTANT=1 bash "$0" "$M/a.md" >/dev/null 2>&1 && bad "mutant (no opinion word) passed"
  sed '/reddit\.com\/r\/msp/s/question 4/question 9/' "$P" > "$M/b.md"
  LB_MUTANT=1 bash "$0" "$M/b.md" >/dev/null 2>&1 && bad "mutant (bad question number) passed"
fi
[ $f = 0 ] && echo "ok lawyer brief sources"
