#!/bin/bash
# Live check (#2574): no unit named in retired-units.d is installed
# in UNIT_DIR (default ~/.config/systemd/user). Passes on CI (none).
D=$(cd "$(dirname "$0")/.." && pwd)
U=${UNIT_DIR:-$HOME/.config/systemd/user}
bad=0
for f in "$D"/modules/claude/continuous-work/retired-units.d/*; do
  while read -r n _; do
    case "$n" in ''|'#'*) continue ;; esac
    for e in timer service; do
      [ ! -e "$U/$n.$e" ] || { echo "FAIL still installed: $n.$e"; bad=1; }
    done
  done <"$f"
done
[ $bad = 0 ] && echo "ok: no retired unit installed"
