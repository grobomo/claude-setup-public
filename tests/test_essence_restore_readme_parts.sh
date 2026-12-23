#!/bin/bash
# #2415: the READMEs of modules/essence-tests and modules/restore
# name every file git tracks in their folder (by path from the
# module folder, in backticks; a name may be followed by args).
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0 n=0
for m in essence-tests restore; do
  R=${README:-$D/modules/$m/README.md}
  while IFS= read -r f; do
    p=${f#modules/$m/}
    [ "$p" = README.md ] && continue
    n=$((n+1))
    if ! grep -qE -- "\`$p([\` ]|\$)" "$R"; then
      echo "FAIL: $m README does not name $p"; fail=1
    fi
  done < <(git -C "$D" ls-files "modules/$m")
done
[ $n -gt 0 ] || { echo "FAIL: no tracked files"; exit 1; }
[ $fail = 0 ] && echo "ok: READMEs name all $n files"
exit $fail
