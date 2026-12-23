#!/bin/bash
# #2502: READMEs of role-agents and its
# ux-walker/ name every tracked top-level
# part as a bullet head (`NAME` before
# the first colon) in "## Parts", and
# no stale file. RA_README, UX_README
# override the files (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
R=modules/claude/role-agents
fail=0
# check DIR README: heads vs parts
check() {
  local m=$1 rd=$2 heads parts n h
  # shellcheck disable=SC2016
  heads=$(awk '/^## /{p=($0=="## Parts")}
    p' "$rd" | grep '^- `' |
    sed 's/^- `\([^`]*\)`.*/\1/')
  parts=$(git -C "$D" ls-files "$m" |
    sed "s|^$m/||" |
    awk -F/ '{print ($2!=""?
      $1"/":$1)}' | sort -u)
  for n in $parts; do
    echo "$heads" | grep -qxF -- "$n" ||
      { echo "FAIL: $m no bullet $n"
        fail=1; }
  done
  for h in $heads; do
    echo "$parts" | grep -qxF -- "$h" ||
      { echo "FAIL: $m stale $h"
        fail=1; }
  done
}
ra=${RA_README:-$D/$R/README.md}
ux=${UX_README:-$D/$R/ux-walker/README.md}
check $R "$ra"
check $R/ux-walker "$ux"
[ $fail = 0 ] &&
  echo "ok: READMEs name every part"
exit $fail
