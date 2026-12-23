#!/bin/bash
# #2373: modules/network and modules/system READMEs name every top-level file and dir.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in network system; do
  R=$D/modules/$m
  F=${README:-$R/README.md}
  [ -f "$F" ] || { echo "FAIL: no README for $m"; fail=1; continue; }
  for p in "$R"/*; do
    n=$(basename "$p")
    case $n in __pycache__|README.md) continue;; esac
    [ -d "$p" ] && n=$n/
    if ! grep -qF -- "\`$n\`" "$F"; then
      echo "FAIL: $m README does not name $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: network and system READMEs name every part"
exit $fail
