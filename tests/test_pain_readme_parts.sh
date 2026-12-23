#!/bin/bash
# #2506: each README under
# modules/pain names every tracked
# top-level part as a bullet head
# (`NAME` before the first colon of
# a "- " line). Dirs get a
# trailing slash. README_DIR overrides
# the dir name, README the file
# (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for M in modules/pain \
  modules/pain/producers \
  modules/pain/runbooks \
  modules/pain/sensors; do
  rd=$D/$M/README.md
  [ -n "$README" ] &&
    [ "$M" = modules/pain ] &&
    rd=$README
  heads=$(grep '^- `' "$rd" |
    sed 's/^- `\([^`]*\)`.*/\1/')
  parts=$(git -C "$D" ls-files "$M" |
    sed "s|^$M/||" |
    awk -F/ '{print ($2!=""?
      $1"/":$1)}' | sort -u)
  for n in $parts; do
    echo "$heads" |
      grep -qxF -- "$n" ||
      { echo "FAIL: $M: no bullet $n"
        fail=1; }
  done
done
[ $fail = 0 ] &&
  echo "ok: READMEs name every part"
exit $fail
