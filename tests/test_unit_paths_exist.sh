#!/usr/bin/env bash
# Guard (#2928): every %h/claude-setup/X or $HOME/claude-setup/X
# in a .service or .timer under modules/ must be a file in this
# repo, and no unit may name a claude-setup-public path (that
# clone is not on the server).
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
cd "$R" || exit 1
fail=0
units=$(find modules -name '*.service' -o -name '*.timer' | sort)
for f in $units; do
  # Skip comment lines; a bare word after the prefix is X.
  # shellcheck disable=SC2016 # literal $HOME on purpose
  while read -r x; do
    if [ -z "$x" ] || [ -e "$x" ]; then continue; fi
    echo "FAIL $f: claude-setup/$x is not in the repo"
    fail=1
  done < <(grep -v '^[[:space:]]*#' "$f" |
    grep -oE '(%h|\$HOME)/claude-setup/[A-Za-z0-9._/-]+' |
    sed -E 's#^(%h|\$HOME)/claude-setup/##' | sort -u)
  if grep -v '^[[:space:]]*#' "$f" | grep -q 'claude-setup-public'; then
    echo "FAIL $f: names claude-setup-public"
    fail=1
  fi
done
[ "$fail" = 0 ] && echo "PASS unit paths exist"
exit $fail
