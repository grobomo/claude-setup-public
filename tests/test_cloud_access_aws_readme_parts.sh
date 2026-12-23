#!/bin/bash
# #2504: the READMEs of cloud-access/aws
# and essence-tests/tasks name each
# tracked file as a bullet head
# (`NAME`: ...), and no stale file.
# README_AWS / README_TASKS override
# the files (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
check() { # dir readme stale-glob
  local m=$1 rd=$2 g=$3 heads parts n h
  # shellcheck disable=SC2016
  heads=$(grep '^- `' "$rd" |
    sed 's/^- `\([^`]*\)`.*/\1/')
  parts=$(git -C "$D" ls-files "$m" |
    sed "s|^$m/||" | grep -v '/' |
    grep -vx README.md)
  for n in $parts; do
    echo "$heads" | grep -qxF -- "$n" ||
      { echo "FAIL: $m: no bullet $n"
        fail=1; }
  done
  for h in $heads; do
    # shellcheck disable=SC2254
    case $h in $g) ;; *) continue;; esac
    echo "$parts" | grep -qxF -- "$h" ||
      { echo "FAIL: $m: stale $h"
        fail=1; }
  done
}
check modules/cloud-access/aws \
  "${README_AWS:-$D/modules/cloud-access/aws/README.md}" "*"
check modules/essence-tests/tasks \
  "${README_TASKS:-$D/modules/essence-tests/tasks/README.md}" "task-*"
[ $fail = 0 ] && echo "ok: READMEs name every part"
exit $fail
