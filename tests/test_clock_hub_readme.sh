#!/bin/bash
# #2381: modules/clock/README.md and modules/hub/README.md each name every
# tracked top-level file and dir of their module (in backticks, dirs with a
# trailing /). README_clock / README_hub override the file (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in clock hub; do
  var=README_$m
  rd=${!var:-$D/modules/$m/README.md}
  for n in $(git -C "$D" ls-files "modules/$m" | sed "s|^modules/$m/||" | awk -F/ '{print ($2 != "" ? $1 "/" : $1)}' | sort -u); do
    [ "$n" = README.md ] && continue
    if ! grep -qF -- "\`$n\`" "$rd"; then
      echo "FAIL: modules/$m README does not name $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: clock and hub READMEs name every part"
exit $fail
