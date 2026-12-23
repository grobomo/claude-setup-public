#!/bin/bash
# tools/README.md lists every file or folder in tools/ once as
# "- `NAME`:" (sections Tools A-G and Tools H-Z), and every such
# line names something that exists (#2394, part of #1728).
R=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
sec=$(awk '/^## Tools /{f=1;next} /^## /{f=0} f' "$R/tools/README.md")
fail=0
for p in "$R"/tools/*; do
  n=$(basename "$p"); [ -d "$p" ] && n="$n/"
  case $n in README.md|__pycache__/) continue;; esac
  c=$(printf '%s\n' "$sec" | grep -cF -- "- \`$n\`:")
  [ "$c" = 1 ] || { echo "FAIL: $n listed $c times"; fail=1; }
done
while IFS= read -r n; do
  [ -e "$R/tools/$n" ] || { echo "FAIL: stale line: $n"; fail=1; }
done < <(printf '%s\n' "$sec" | sed -n 's/^- `\([^`]*\)`:.*/\1/p')
[ $fail = 0 ] && echo "ok: tools/README.md matches tools/"
exit $fail
