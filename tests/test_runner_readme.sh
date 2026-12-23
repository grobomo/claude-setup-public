#!/bin/bash
# #2364: modules/runner/README.md names every top-level file and dir in modules/runner.
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/modules/runner
fail=0
for p in "$R"/*; do
  n=$(basename "$p")
  case $n in __pycache__|README.md) continue;; esac
  [ -d "$p" ] && n=$n/
  if ! grep -qF -- "\`$n\`" "${README:-$R/README.md}"; then
    echo "FAIL: README does not name $n"; fail=1
  fi
done
[ $fail = 0 ] && echo "ok: runner README names every part"
exit $fail
