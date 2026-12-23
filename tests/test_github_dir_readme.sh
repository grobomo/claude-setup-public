#!/bin/bash
# #2389: .github/README.md names (in backticks) every file in
# .github/ and .github/workflows/.
D=$(cd "$(dirname "$0")/.." && pwd)
G=${GITHUB_DIR:-$D/.github}
R=${README:-$G/README.md}
[ -f "$R" ] || { echo "FAIL: no $R"; exit 1; }
fail=0 n=0
for f in "$G"/* "$G"/workflows/*; do
  [ -f "$f" ] || continue
  b=${f##*/}
  [ "$b" = README.md ] && continue
  n=$((n+1))
  grep -qF "\`$b\`" "$R" ||
    { echo "FAIL: README does not name $b"; fail=1; }
done
[ $n -gt 0 ] || { echo "FAIL: no files found"; exit 1; }
[ $fail = 0 ] && echo "ok: README names all $n files"
exit $fail
