#!/bin/bash
# #2390: modules/pain/README.md names every tracked file of modules/pain
# (top level by name, subdirs by path, e.g. `sensors/main-red`).
D=$(cd "$(dirname "$0")/.." && pwd)
M=modules/pain
README=${README:-$D/$M/README.md}
fail=0; n=0
while IFS= read -r f; do
  f=${f#"$M"/}
  [ "$f" = README.md ] && continue
  case $f in */__pycache__/*|__pycache__/*) continue;; esac
  n=$((n+1))
  if ! grep -qF -- "\`$f\`" "$README"; then
    echo "FAIL: README does not name $f"; fail=1
  fi
done < <(git -C "$D" ls-files "$M")
[ "$n" -ge 50 ] || { echo "FAIL: only $n files listed"; fail=1; }
[ $fail = 0 ] && echo "ok: pain README names all $n files"
exit $fail
