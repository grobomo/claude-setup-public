#!/bin/bash
# #2413: modules/remote-workers and modules/console-runner READMEs each name
# every tracked top-level file and dir (backticks, dirs with a trailing /) and
# every file inside their tests/ dir. README_NAME overrides (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in remote-workers console-runner; do
  var=README_${m//-/_}
  rd=${!var:-$D/modules/$m/README.md}
  for n in $(git -C "$D" ls-files "modules/$m" | sed "s|^modules/$m/||" | awk -F/ '{print ($2 != "" ? $1 "/" : $1); if ($1 == "tests" && $2 != "") print $2}' | sort -u); do
    [ "$n" = README.md ] && continue
    if ! grep -qF -- "\`$n\`" "$rd"; then
      echo "FAIL: modules/$m README does not name $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: remote-workers and console-runner READMEs name every part"
exit $fail
