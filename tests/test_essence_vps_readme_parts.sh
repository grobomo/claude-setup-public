#!/bin/bash
# #2518 (part of #1728): modules/essence-tests/README.md names every
# tracked top-level part as a bullet head (dirs with a trailing slash),
# no stale part; modules/vps-builder/README.md has a bullet for roles/
# and for each role dir. ROOT overrides the repo root (mutation tests).
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0
heads_of() {
  # shellcheck disable=SC2016
  grep '^- `' "$1" | sed 's/^- `\([^`]*\)`.*/\1/'
}
M=modules/essence-tests
heads=$(heads_of "$D/$M/README.md")
parts=$(git -C "$D" ls-files "$M" | sed "s|^$M/||" |
  awk -F/ '{print ($2!=""?$1"/":$1)}' | sort -u)
for n in $parts; do
  [ "$n" = README.md ] && continue
  grep -qxF -- "$n" <<<"$heads" || { echo "FAIL: $M: no bullet $n"; fail=1; }
done
for h in $heads; do
  grep -qxF -- "$h" <<<"$parts" || { echo "FAIL: $M: stale bullet $h"; fail=1; }
done
M=modules/vps-builder
heads=$(heads_of "$D/$M/README.md")
roles=$(git -C "$D" ls-files "$M/roles" | sed "s|^$M/roles/||" |
  awk -F/ '$2!=""{print $1}' | sort -u)
for n in roles/ $roles; do
  grep -qxF -- "$n" <<<"$heads" || { echo "FAIL: $M: no bullet $n"; fail=1; }
done
[ $fail = 0 ] && echo "ok: READMEs name every part"
exit $fail
