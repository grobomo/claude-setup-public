#!/bin/bash
# #2384: scripts/, config/ and .githooks/ each have a README.md
# that names every file git tracks in that folder (subfolder
# files by their path below the folder). Pattern: #2369.
D=$(cd "$(dirname "$0")/.." && pwd)
DIRS=${DIRS:-scripts config .githooks}
fail=0 n=0
for d in $DIRS; do
  R=$D/$d/README.md
  [ -f "$R" ] || { echo "FAIL: no $d/README.md"; fail=1; continue; }
  while IFS= read -r f; do
    p=${f#"$d"/}
    [ "$p" = README.md ] && continue
    n=$((n+1))
    if ! grep -qF -- "\`$p\`" "$R"; then
      echo "FAIL: $d/README.md does not name $p"; fail=1
    fi
  done < <(git -C "$D" ls-files -- "$d")
done
[ $n -gt 0 ] || { echo "FAIL: no tracked files"; exit 1; }
[ $fail = 0 ] && echo "ok: READMEs name all $n files"
exit $fail
