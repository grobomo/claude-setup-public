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
  # #2382: code lines (4-space indent) fit the 38-column phone.
  w=$(awk '/^    /&&length>38{print NR": "$0}' "$F")
  [ -z "$w" ] || { echo "FAIL: $m README code over 38 cols: $w"; fail=1; }
done
# #2388: system README names the 5 root-in-container tests.
S=${README:-$D/modules/system/README.md}
for t in apply_system_updates install_dev_tools \
  install_podman_and_man_pages run_maintenance \
  setup_log_rotation; do
  grep -qF -- "test_$t.sh" "$S" ||
    { echo "FAIL: system README lacks test_$t.sh"; fail=1; }
done
[ $fail = 0 ] && echo "ok: network and system READMEs name every part, code fits 38 cols, container tests named"
exit $fail
