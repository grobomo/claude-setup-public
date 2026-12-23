#!/bin/bash
# #2391: modules/vps-builder README names every top-level entry and every role.
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/modules/vps-builder
F=${README:-$R/README.md}
fail=0
for p in "$R"/* "$R"/roles/*; do
  n=$(basename "$p")
  case $n in __pycache__|README.md|roles) continue;; esac
  [ -d "$p" ] && n=$n/
  # a role dir is named without the slash too
  if ! grep -qF -- "\`$n\`" "$F" && ! grep -qF -- "\`${n%/}\`" "$F"; then
    echo "FAIL: vps-builder README does not name $n"; fail=1
  fi
done
[ $fail = 0 ] && echo "ok: vps-builder README names every part"
exit $fail
