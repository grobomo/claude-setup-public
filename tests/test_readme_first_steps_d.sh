#!/bin/bash
# #2437: two module READMEs have a "## First steps" heading with
# at least one non-blank line below it, before the next heading.
D=$(cd "$(dirname "$0")/.." && pwd)
fail=0
for m in video-frames watchdog; do
  r="$D/modules/$m/README.md"
  n=$(awk '/^## First steps$/{f=1;next} /^#{1,6} /{f=0}
    f&&NF{c++} END{print c+0}' "$r" 2>/dev/null)
  if [ "${n:-0}" -lt 1 ]; then
    echo "FAIL: modules/$m/README.md: no First steps text"; fail=1
  fi
done
[ $fail = 0 ] && echo "ok: two READMEs have First steps"
exit $fail
