#!/bin/bash
# #2516 (part of #1728): the READMEs of modules/claude/{office-watchdog,
# hide-pr-attribution,install,weekly-report,major-digest} name every tracked
# top-level part (dirs with a trailing slash) as a bullet head, and no stale part.
# ROOT overrides the repo root (mutation tests).
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0
for m in office-watchdog hide-pr-attribution install weekly-report major-digest; do
  M=modules/claude/$m
  rd=$D/$M/README.md
  # shellcheck disable=SC2016
  heads=$(grep '^- `' "$rd" | sed 's/^- `\([^`]*\)`.*/\1/')
  parts=$(git -C "$D" ls-files "$M" | sed "s|^$M/||" |
    awk -F/ '{print ($2!=""?$1"/":$1)}' | sort -u)
  for n in $parts; do
    [ "$n" = README.md ] && continue
    grep -qxF -- "$n" <<<"$heads" || { echo "FAIL: $M: no bullet $n"; fail=1; }
  done
  for h in $heads; do
    grep -qxF -- "$h" <<<"$parts" || { echo "FAIL: $M: stale bullet $h"; fail=1; }
  done
done
[ $fail = 0 ] && echo "ok: READMEs name every part"
exit $fail
