#!/bin/bash
# #2414: modules/social-secretary/README.md and modules/browsing/README.md each
# name every tracked top-level file and dir of their module (in backticks, dirs
# with a trailing /). README_social_secretary / README_browsing override the
# file (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in social-secretary browsing; do
  var=README_${m//-/_}
  rd=${!var:-$D/modules/$m/README.md}
  for n in $(git -C "$D" ls-files "modules/$m" | sed "s|^modules/$m/||" | awk -F/ '{print ($2 != "" ? $1 "/" : $1)}' | sort -u); do
    [ "$n" = README.md ] && continue
    if ! grep -qF -- "\`$n\`" "$rd"; then
      echo "FAIL: modules/$m README does not name $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: social-secretary and browsing READMEs name every part"
exit $fail
