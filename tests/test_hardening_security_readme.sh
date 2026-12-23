#!/bin/bash
# #2372: modules/hardening/README.md and modules/security/README.md name every
# top-level entry of their module (git ls-files, so a stray local dir does not count).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in hardening security; do
  r=$D/modules/$m/README.md
  if [ ! -f "$r" ]; then echo "FAIL modules/$m/README.md missing"; fail=1; continue; fi
  while IFS= read -r n; do
    [ "$n" = README.md ] && continue
    if ! grep -qF -- "\`$n\`" "$r"; then
      echo "FAIL modules/$m/README.md does not name $n"; fail=1
    fi
  done < <(git -C "$D" ls-files "modules/$m" | sed "s|^modules/$m/||" | awk -F/ '{print (NF>1)?$1"/":$1}' | sort -u)
done
[ $fail = 0 ] && echo "ok   both READMEs name every part"
exit $fail
