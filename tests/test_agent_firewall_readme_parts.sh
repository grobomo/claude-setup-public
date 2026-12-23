#!/bin/bash
# #2429: modules/agent-firewall/README.md
# has a bullet headed `NAME` for every
# entry of the module except README.md,
# __pycache__ and tests. ROOT overrides
# the repo root (mutation tests).
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
M=$D/modules/agent-firewall
fail=0
heads=$(grep '^- `' "$M/README.md" |
  sed 's/^- `\([^`]*\)`.*/\1/')
for p in "$M"/* "$M"/.[!.]*; do
  [ -e "$p" ] || continue
  n=$(basename "$p")
  case $n in
    README.md|__pycache__|tests) continue ;;
  esac
  [ -d "$p" ] && n=$n/
  echo "$heads" | grep -qxF -- "$n" ||
    { echo "FAIL: no bullet $n"
      fail=1; }
done
[ $fail = 0 ] &&
  echo "ok: README names every part"
exit $fail
