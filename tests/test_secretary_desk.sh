#!/bin/bash
# Tests for the live desk link (#1327): desk-urgent counts in
# shellcheck disable=SC2016
# urgent(); `taken` items are never handed by `next`.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export SECRETARY_DB=$T/s.db REPO=o/r BOARD_CMD="" GH=/bin/false
S="python3 -I $ROOT/tools/secretary"
urg() { $S status 2>&1 | grep -o 'urgent [0-9]*' | cut -d' ' -f2; }
out=$($S status 2>&1); check "D0 starts at urgent 0" '[ "$(urg)" = 0 ]'
out=$($S add-local desk-urgent "approve the deploy" "user asked" 2>&1)
check "D1 desk-urgent queued" 'echo "$out" | grep -q queued'
check "D2 urgent count rises" '[ "$(urg)" = 1 ]'
$S add-local sketch "keep me" "x" >/dev/null 2>&1
$S add-local chat "taken one" "y" >/dev/null 2>&1
id=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT id FROM items WHERE title=\"taken one\"").fetchone()[0])' "$SECRETARY_DB")
out=$($S taken "$id" 2>&1); check "D3 taken ok" '[ $? -eq 0 ] && echo "$out" | grep -q taken'
out=$($S taken "$id" 2>&1); check "D4 taken twice refused" '[ $? -ne 0 ] && echo "$out" | grep -q already'
out=$($S taken 9999 2>&1); check "D5 unknown item refused" '[ $? -ne 0 ]'
all=""; for _ in 1 2 3 4; do all="$all$($S next 2>&1)"; $S status >/dev/null 2>&1; done
check "D6 next never hands the taken item" '! echo "$all" | grep -q "taken one"'
check "D7 next hands another item" 'echo "$all" | grep -q "keep me\|approve the deploy"'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
