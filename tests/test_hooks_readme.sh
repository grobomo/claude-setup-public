#!/bin/bash
# #2369: modules/hooks/README.md names every file git tracks
# under modules/hooks (lib/ files by their lib/ path).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${README:-$D/modules/hooks/README.md}
fail=0 n=0
while IFS= read -r f; do
  p=${f#modules/hooks/}
  [ "$p" = README.md ] && continue
  n=$((n+1))
  if ! grep -qF -- "\`$p\`" "$R"; then
    echo "FAIL: README does not name $p"; fail=1
  fi
done < <(git -C "$D" ls-files modules/hooks)
[ $n -gt 0 ] || { echo "FAIL: no tracked files"; exit 1; }
[ $fail = 0 ] && echo "ok: hooks README names all $n files"
exit $fail
