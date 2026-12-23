#!/bin/bash
# #2451: every modules/*/README.md has a "## First steps" heading with
# at least one non-blank line below it, before the next heading.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0; total=0
for r in "$D"/modules/*/README.md; do
  total=$((total+1))
  n=$(awk '/^## First steps$/{f=1;next} /^#{1,6} /{f=0}
    f&&NF{c++} END{print c+0}' "$r" 2>/dev/null)
  if [ "${n:-0}" -lt 1 ]; then
    echo "FAIL: ${r#$D/}: no First steps text"; fail=1
  fi
done
[ "$total" -ge 1 ] || { echo "FAIL: no module READMEs found"; fail=1; }
[ $fail = 0 ] && echo "ok: $total module READMEs have First steps"
exit $fail
