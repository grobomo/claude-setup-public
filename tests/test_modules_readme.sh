#!/bin/bash
# modules/README.md has one bullet
# "- `NAME/`:" per directory in
# modules/,
# and every bullet names a directory
# that exists (#2428, part of #1728).
D=$(dirname "$0")/..
R=${ROOT:-$(cd "$D" && pwd)}
F=$R/modules/README.md
fail=0
for p in "$R"/modules/*/; do
  n=$(basename "$p")
  c=$(grep -cF -- "- \`$n/\`:" "$F")
  [ "$c" = 1 ] || {
    echo "FAIL: $n listed $c times"
    fail=1
  }
done
while IFS= read -r n; do
  [ -d "$R/modules/$n" ] || {
    echo "FAIL: stale bullet: $n"
    fail=1
  }
done < <(sed -n \
  's/^- `\(.*\)\/`:.*/\1/p' "$F")
[ $fail = 0 ] && echo "ok: modules"
exit $fail
