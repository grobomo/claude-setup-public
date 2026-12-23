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
# #2396: code lines (fenced or 4-space indent) in the module READMEs fit 38 columns.
for f in "$R"/*/README.md; do
  awk -v F="${f#"$D"/}" '/^```/{c=!c;next} (c||/^    /) && length>38 {print "FAIL: "F":"FNR": code line over 38 columns"; bad=1} END{exit bad}' "$f" || fail=1
done
[ $fail = 0 ] && echo "ok: monitoring README names every part"
exit $fail
