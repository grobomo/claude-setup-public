#!/bin/bash
# Tests for #1971: run-scenario refuses arguments after NAME; options in any order.
set -u
cd "$(dirname "$0")/.." || exit 1
export HARNESS_NO_SLOT=1
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
RS=tests/harness/run-scenario
$RS lease-expires --target hub >"$T/o" 2>&1; rc=$?
if [ "$rc" = 2 ] && grep -q "unexpected argument '--target' after NAME" "$T/o"; then ok "trailing --target refused"; else bad "trailing --target rc=$rc"; fi
$RS lease-expires extra >"$T/o" 2>&1; rc=$?
if [ "$rc" = 2 ]; then ok "extra word refused"; else bad "extra word rc=$rc"; fi
if [ -f modules/hub/hub.py ]; then
    $RS --target hub lease-expires >/dev/null 2>&1; rc=$?
    if [ "$rc" = 0 ]; then ok "--target before NAME"; else bad "--target before NAME rc=$rc"; fi
    $RS --container --target hub lease-expires --x >/dev/null 2>&1; rc=$?
    if [ "$rc" = 2 ]; then ok "--container then --target parse"; else bad "container order rc=$rc"; fi
fi
$RS --target bogus lease-expires >/dev/null 2>&1; rc=$?
if [ "$rc" = 1 ]; then ok "bad target still 1"; else bad "bad target rc=$rc"; fi
[ "$fails" = 0 ] || exit 1
