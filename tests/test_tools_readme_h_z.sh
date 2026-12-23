#!/bin/bash
# Every file or folder in tools/ starting with h-z must be listed
# once as a backticked name in tools/README-h-z.md (#2387).
R=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
f="$R/tools/README-h-z.md"
[ -f "$f" ] || { echo "FAIL: $f missing"; exit 1; }
fail=0
for p in "$R"/tools/[h-zH-Z]*; do
  n=$(basename "$p"); [ -d "$p" ] && n="$n/"
  case $n in README*) continue;; esac
  c=$(grep -cF -- "- \`$n\`:" "$f")
  [ "$c" = 1 ] || { echo "FAIL: $n listed $c times"; fail=1; }
done
[ $fail = 0 ] && echo "ok: all tools h-z listed once"
exit $fail
