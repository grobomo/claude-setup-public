#!/bin/bash
# #2366: the README of modules/cutover and modules/phase5 names every
# top-level tracked entry of its module (a file, or a directory by name).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in cutover phase5; do
  r="$D/modules/$m/README.md"
  if [ ! -f "$r" ]; then echo "FAIL: modules/$m/README.md missing"; fail=1; continue; fi
  for e in $(git -C "$D" ls-files "modules/$m" | sed -e "s#^modules/$m/##" -e 's#/.*##' | sort -u); do
    [ "$e" = README.md ] && continue
    # a directory must be named with its slash ("units/"), a file by name
    n=$e; [ -d "$D/modules/$m/$e" ] && n="$e/"
    if ! grep -qF -- "$n" "$r"; then echo "FAIL: modules/$m/README.md does not name $e"; fail=1; fi
  done
done
[ $fail = 0 ] && echo "ok: both READMEs name every top-level entry"
exit $fail
