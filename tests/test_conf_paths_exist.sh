#!/bin/bash
# Every path in column 1 of tools/local-tests.d/*.conf exists (#1023):
# removing a tool must remove its conf line too.
cd "$(dirname "$0")/.." || exit 1
bad=0
for f in tools/local-tests.d/*.conf; do
  while IFS=$'\t' read -r p _; do
    case $p in ''|'#'*|*' '*) continue ;; esac
    # a column-1 entry is a file, a folder or a name prefix
    [ -e "$p" ] || [ -n "$(git ls-files -- "$p*" | head -1)" ] || { echo "FAIL $f: missing $p"; bad=1; }
  done <"$f"
done
[ $bad = 0 ] && echo "ok: all conf paths exist"
exit $bad
