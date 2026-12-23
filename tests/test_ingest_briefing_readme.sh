#!/bin/bash
# #2365: every top-level file of modules/ingest and modules/briefing is named in that
# module's README.md (git ls-files, so a stray local file does not count).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in ingest briefing; do
  r="$D/modules/$m/README.md"
  if [ ! -f "$r" ]; then echo "FAIL modules/$m/README.md missing"; fail=1; continue; fi
  while IFS= read -r f; do
    b=${f##*/}
    [ "$b" = README.md ] && continue
    if ! grep -qF -- "\`$b\`" "$r"; then
      echo "FAIL modules/$m/README.md does not name $b"; fail=1
    fi
  done < <(git -C "$D" ls-files "modules/$m" | grep -Ev "^modules/$m/.+/")
  # the units directory counts too
  while IFS= read -r f; do
    b=${f##*/}
    grep -qF -- "\`$b\`" "$r" || { echo "FAIL modules/$m/README.md does not name $b"; fail=1; }
  done < <(git -C "$D" ls-files "modules/$m" | grep -E "^modules/$m/units/[^/]+$")
done
[ $fail = 0 ] && echo "ok   both READMEs name every file"
exit $fail
