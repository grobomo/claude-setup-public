#!/bin/bash
# #2505 (part of #1728): each hub README names every tracked
# file and dir next to it in a bullet head: "- `NAME`: ..."
# (dirs with a trailing /). HUB_ROOT overrides the tree.
D=$(cd "$(dirname "$0")/.." && pwd)
R=${HUB_ROOT:-$D}
fail=0
for d in modules/hub modules/hub/migrations \
  modules/hub/contract modules/hub/stub; do
  rd=$R/$d/README.md
  [ -f "$rd" ] || { echo "FAIL: no $d/README.md"; fail=1; continue; }
  names=$(git -C "$D" ls-files "$d" | sed "s|^$d/||" |
    awk -F/ '{print ($2 != "" ? $1 "/" : $1)}' | sort -u)
  for n in $names; do
    [ "$n" = README.md ] && continue
    if ! grep -qF -- "- \`$n\`:" "$rd"; then
      echo "FAIL: $d/README.md has no bullet for $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: hub READMEs have a bullet per part"
exit $fail
