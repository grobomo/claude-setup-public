#!/bin/bash
# #2371: READMEs of modules/backup and modules/cloud-access name every top-level entry.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in backup cloud-access; do
  R=$D/modules/$m
  for p in "$R"/*; do
    n=$(basename "$p")
    case $n in __pycache__|README.md) continue;; esac
    [ -d "$p" ] && n=$n/
    if ! grep -qF -- "\`$n\`" "$R/README.md"; then
      echo "FAIL: $m README does not name $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: backup and cloud-access READMEs name every part"
exit $fail
