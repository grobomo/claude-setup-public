#!/bin/sh
# #1900: every modules/**/install*.sh that deploy-main may run (a line
# "# deploy-rerun: run [ARGS]") must accept that call: ARGS plus
# --dry-run exits 0 in a temp HOME/UNIT_DIR. Others are never run.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0; n=0
for f in $(find modules -name 'install*.sh' | sort); do
  l=$(grep -m1 -E '^# deploy-rerun: run([[:space:]]|$)' "$f") || continue
  n=$((n+1)); a=${l#'# deploy-rerun: run'}
  case "$a" in *[!A-Za-z0-9_./=\ -]*) echo "FAIL $f: odd chars in ARGS"; fail=1; continue ;; esac
  case " $a" in " install"*) echo "FAIL $f: ARGS must not start with install"; fail=1; continue ;; esac
  if HOME=$T UNIT_DIR=$T/u STATE_DIR=$T/s sh "$f" $a --dry-run </dev/null >"$T/out" 2>&1; then
    echo "PASS $f"
  else echo "FAIL $f: sh $f$a --dry-run"; sed 's/^/  /' "$T/out"; fail=1; fi
done
[ "$n" -gt 0 ] || { echo "FAIL no marked installer found"; fail=1; }
exit $fail
