#!/bin/bash
# #2511: modules/video-frames/README.md
# names every tracked top-level part
# as a bullet head (`NAME` then a
# colon at the start of a "- " line)
# and names no stale part. README overrides the
# file (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
M=modules/video-frames
rd=${README:-$D/$M/README.md}
fail=0
# shellcheck disable=SC2016
heads=$(grep '^- `[^`]*`:' "$rd" |
  sed 's/^- `\([^`]*\)`:.*/\1/')
parts=$(git -C "$D" ls-files "$M" |
  sed "s|^$M/||" |
  grep -v '^README.md$' |
  awk -F/ '{print ($2!=""?
    $1"/":$1)}' | sort -u)
for n in $parts; do
  grep -qxF -- "$n" <<<"$heads" ||
    { echo "FAIL: no bullet $n"
      fail=1; }
done
for h in $heads; do
  grep -qxF -- "$h" <<<"$parts" ||
    { echo "FAIL: stale bullet $h"
      fail=1; }
done
[ $fail = 0 ] &&
  echo "ok: README names every part"
exit $fail
