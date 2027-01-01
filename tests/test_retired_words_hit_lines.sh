#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4852: the retired-word lint must print each hit as a FAIL line,
# because run-local-tests keeps only FAIL lines of a failing suite.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tools"
echo 'x=pin-of-3' >"$T/tools/planted" # retired-ok
out=$(ROOT=$T NOGIT=1 bash "$D/tests/test_no_retired_assign_words.sh" 2>&1); rc=$?
[ "$rc" = 1 ] || { echo "FAIL lint rc=$rc, want 1"; exit 1; }
want='FAIL hit: tools/planted:1:x=pin-of-3' # retired-ok
printf '%s\n' "$out" | grep -qxF "$want" || { echo "FAIL hit line missing or not FAIL-prefixed: $out"; exit 1; }
echo "PASS hit printed as a FAIL line"
