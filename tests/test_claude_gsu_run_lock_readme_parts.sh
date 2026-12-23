#!/bin/bash
# #2501: the READMEs of claude/gsu-run and
# claude/lock name every tracked top-level
# part as a bullet head (`NAME` before the
# first colon of a "- " line) and no stale
# file. README_DIR overrides the READMEs
# dir prefix (mutation tests): it holds
# gsu-run.md and lock.md.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
check() { # module name
  local m=$1 rd=$2 heads parts n h
  # shellcheck disable=SC2016
  heads=$(grep '^- `' "$rd" |
    sed 's/^- `\([^`]*\)`.*/\1/')
  parts=$(git -C "$D" ls-files "$m" |
    sed "s|^$m/||" | grep -v '^README.md$' |
    awk -F/ '{print ($2!=""?$1"/":$1)}' |
    sort -u)
  for n in $parts; do
    grep -qxF -- "$n" <<<"$heads" ||
      { echo "FAIL: $m: no bullet $n"
        fail=1; }
  done
  for h in $heads; do
    grep -qxF -- "$h" <<<"$parts" ||
      { echo "FAIL: $m: stale bullet $h"
        fail=1; }
  done
}
P=modules/claude
G=$D/$P/gsu-run/README.md
L=$D/$P/lock/README.md
if [ -n "${README_DIR:-}" ]; then
  G=$README_DIR/gsu-run.md
  L=$README_DIR/lock.md
fi
check $P/gsu-run "$G"
check $P/lock "$L"
[ $fail = 0 ] && echo "ok: READMEs name every part"
exit $fail
