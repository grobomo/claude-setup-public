#!/bin/bash
# #2515: READMEs of continuous-work
# and its flow-actions/, stop-rules/
# name every tracked top-level part as
# a bullet head (`NAME` before the
# first colon of a "- " line), and
# name no stale file. README(_FA/_SR)
# and README_SR override the files
# (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
M=modules/claude/continuous-work
fail=0
# check_dir SUBDIR README_FILE
check_dir() {
  local b=$M rd=$2 hs ps n h
  [ -n "$1" ] && b=$M/$1
  # shellcheck disable=SC2016
  hs=$(grep '^- `' "$rd" |
    sed 's/^- `\([^`]*\)`.*/\1/')
  ps=$(git -C "$D" ls-files "$b" |
    sed "s|^$b/||" |
    awk -F/ '{print ($2!=""?
      $1"/":$1)}' | sort -u)
  for n in $ps; do
    echo "$hs" | grep -qxF "$n" || {
      echo "FAIL: $b: no bullet $n"
      fail=1; }
  done
  for h in $hs; do
    echo "$ps" | grep -qxF "$h" || {
      echo "FAIL: $b: stale $h"
      fail=1; }
  done
}
F=$D/$M/flow-actions/README.md
S=$D/$M/stop-rules/README.md
R=$D/$M/README.md
check_dir "" "${README:-$R}"
check_dir flow-actions \
  "${README_FA:-$F}"
check_dir stop-rules \
  "${README_SR:-$S}"
[ $fail = 0 ] &&
  echo "ok: READMEs name every part"
exit $fail
