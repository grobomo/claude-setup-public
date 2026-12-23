#!/bin/bash
# #2460: vps-builder roles/, files/, group_vars/ READMEs name every entry.
# README_roles / README_files / README_group_vars override (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/modules/vps-builder
fail=0
for m in roles files group_vars; do
  var=README_$m
  F=${!var:-$R/$m/README.md}
  for p in "$R/$m"/*; do
    n=$(basename "$p")
    [ "$n" = README.md ] && continue
    grep -qF -- "\`$n\`" "$F" || { echo "FAIL: $m README does not name $n"; fail=1; }
  done
done
[ $fail = 0 ] && echo "ok: vps-builder sub READMEs name every entry"
exit $fail
