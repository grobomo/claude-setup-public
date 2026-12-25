#!/bin/bash
# Watch group how-tos (#2875): every modules/ tests/ wiki/ path they name exists,
# and no POD_ name or pod-* file is left outside the "Move a node" section.
cd "$(dirname "$0")/../.." || exit 1
fail=0
bad() { echo "FAIL: $*"; fail=1; }
for H in wiki/howto/set-up-watch-group.md wiki/howto/set-up-watch-group-github.md; do
  [ -f "$H" ] || { bad "missing $H"; continue; }
  for p in $(grep -oE '(modules|tests|wiki)/[A-Za-z0-9_./-]+' "$H" | sed 's/[.,]*$//' | sort -u); do
    [ -e "$p" ] || bad "$H names $p, which does not exist"
  done
  # drop the move section (heading to end of file), then look for old names
  awk '/^## Move a node from the old pod-/{exit} {print}' "$H" > "${TMPDIR:-/tmp}/howto.$$"
  grep -nE 'POD_|pod-(beat|peers|check)|check-pod' "${TMPDIR:-/tmp}/howto.$$" | sed "s|^|FAIL: $H outside move section: |" | grep . && fail=1
  rm -f "${TMPDIR:-/tmp}/howto.$$"
done
grep -q 'wrapper modules/deadman/pod-beat' wiki/howto/set-up-watch-group.md || bad "move section does not describe the pod-beat wrapper"
grep -q 'variables keep their names' wiki/howto/set-up-watch-group.md && bad "old line 'keep their names' is still there"
[ $fail = 0 ] && echo "ok"
exit $fail
