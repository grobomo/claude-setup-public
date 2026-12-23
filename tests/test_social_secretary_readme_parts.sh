#!/bin/bash
# #2510: modules/social-secretary/README.md names
# every tracked top-level part (not
# README.md) as a bullet head (NAME
# before the first colon of a "- "
# line), names no stale part, and its
# code lines fit 38 columns. README
# overrides the file (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
M=modules/social-secretary
rd=${README:-$D/$M/README.md}
fail=0
heads=$(grep '^- `' "$rd" |
  sed 's/^- `\([^`]*\)`.*/\1/' |
  grep -vx README.md)
parts=$(git -C "$D" ls-files "$M" |
  sed "s|^$M/||" |
  awk -F/ '{print ($2!=""?$1"/":$1)}' |
  sort -u | grep -vx README.md)
for n in $parts; do
  echo "$heads" | grep -qxF -- "$n" ||
    { echo "FAIL: no bullet $n"
      fail=1; }
done
for h in $heads; do
  echo "$parts" | grep -qxF -- "$h" ||
    { echo "FAIL: stale bullet $h"
      fail=1; }
done
w=$(awk '/^```/{c=!c;next}
  (c||/^    /)&&length>38{print NR}' "$rd")
[ -z "$w" ] ||
  { echo "FAIL: code over 38 cols: $w"
    fail=1; }
[ $fail = 0 ] &&
  echo "ok: README names every part"
exit $fail
