#!/bin/bash
# #2379: each README of modules/watchdog, wiki-viewer and video-frames
# names (in backticks) every top-level file and dir of its module.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in watchdog wiki-viewer video-frames; do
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
[ $fail = 0 ] && echo "ok: the three READMEs name every part"
exit $fail
