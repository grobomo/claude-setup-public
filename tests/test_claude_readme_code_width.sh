#!/bin/bash
# #2395: code lines (fenced or 4-space indented) in six modules/claude READMEs fit 38 columns.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in alarm-agent gsu-run install research subagent-models usage; do
  f=${README_DIR:-$D/modules/claude}/$m/README.md
  out=$(awk '/^```/{c=!c;next} (c||/^    /) && length>38{print FNR": "$0}' "$f")
  [ -n "$out" ] && { echo "FAIL: $m/README.md:"; echo "$out"; fail=1; }
done
[ $fail = 0 ] && echo "ok: code lines fit 38 columns"
exit $fail
