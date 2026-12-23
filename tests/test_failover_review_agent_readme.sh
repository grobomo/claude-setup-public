#!/bin/bash
# #2380: the READMEs of modules/failover and modules/review-agent name every top-level entry.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in failover review-agent; do
  R=$D/modules/$m
  F=${README:-$R/README.md}
  for p in "$R"/*; do
    n=$(basename "$p")
    case $n in __pycache__|README.md) continue;; esac
    [ -d "$p" ] && n=$n/
    if ! grep -qF -- "\`$n\`" "$F"; then
      echo "FAIL: $m README does not name $n"; fail=1
    fi
  done
done
[ $fail = 0 ] && echo "ok: failover and review-agent READMEs name every part"
exit $fail
