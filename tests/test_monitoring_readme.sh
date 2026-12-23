#!/bin/bash
# #2374: modules/monitoring/README.md names every top-level file and dir in modules/monitoring.
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/modules/monitoring
fail=0
for p in "$R"/*; do
  n=$(basename "$p")
  case $n in __pycache__|README.md) continue;; esac
  [ -d "$p" ] && n=$n/
  if ! grep -qF -- "\`$n\`" "${README:-$R/README.md}"; then
    echo "FAIL: README does not name $n"; fail=1
  fi
done
[ $fail = 0 ] && echo "ok: monitoring README names every part"
exit $fail
