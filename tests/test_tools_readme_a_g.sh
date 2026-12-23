#!/bin/bash
# Every file or folder in tools/ starting with a-g must be listed
# once as a backticked name in tools/README.md "Tools A-G" (#2386).
R=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
sec=$(awk '/^## Tools A-G/{f=1;next} /^## /{f=0} f' "$R/tools/README.md")
fail=0
for p in "$R"/tools/[a-gA-G]*; do
  n=$(basename "$p"); [ -d "$p" ] && n="$n/"
  c=$(printf '%s\n' "$sec" | grep -cF -- "- \`$n\`:")
  [ "$c" = 1 ] || { echo "FAIL: $n listed $c times"; fail=1; }
done
[ $fail = 0 ] && echo "ok: all tools a-g listed once"
exit $fail
