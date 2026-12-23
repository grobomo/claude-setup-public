#!/bin/bash
# #2509: modules/console-runner/
# README.md
# names every tracked top-level part
# as a bullet head (`NAME` before the
# first colon of a "- " line), and
# names no stale file. README
# overrides the file (mutation tests).
# #2425: every line fits 38 columns.
D=$(cd "$(dirname "$0")/.." && pwd)
M=modules/console-runner
rd=${README:-$D/$M/README.md}
fail=0
# list_heads: bullet heads in README
list_heads() {
  # shellcheck disable=SC2016
  grep '^- `' "$rd" |
    sed 's/^- `\([^`]*\)`.*/\1/'
}
# list_parts: top-level names (dirs
# get a trailing slash)
list_parts() {
  git -C "$D" ls-files "$M" |
    sed "s|^$M/||" |
    awk -F/ '{print ($2!=""?
      $1"/":$1)}' |
    sort -u
}
heads=$(list_heads)
parts=$(list_parts)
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
[ $fail = 0 ] &&
  echo "ok: README names every part"
exit $fail
