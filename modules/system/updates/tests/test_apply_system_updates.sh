#!/bin/sh
# Tests for apply-system-updates.sh. Run as root in a throwaway container
# (it really installs updates). EXPECT_PENDING=1: the image is known to
# be behind (e.g. almalinux:10.2), so updates must be found and applied.
# Usage: sh tests/test_apply_system_updates.sh [SCRIPT]
# Checks are strings run later by eval, so shellcheck cannot see that
# $vars in single quotes expand (SC2016) or that rc is used (SC2034).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/apply-system-updates.sh}
[ "$(id -u)" = 0 ] || { echo "FATAL: run as root in a container"; exit 1; }
export UPDATE_LOG=/tmp/upd-test.log; rm -f "$UPDATE_LOG"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
field() { printf '%s\n' "$out" | sed -n "s/^$1: //p" | head -n 1; }

out=$(sh "$S" bogus 2>&1); rc=$?
check "1 unknown command: usage, exit 2" '[ $rc -eq 2 ] && echo "$out" | grep -q "HOW TO RUN"'
out=$(sh "$S" status 2>&1); rc=$?; P0=$(field pending); echo "    status: pending=$P0 security=$(field security)"
check "2 status: exit 0, numeric pending, reboot line" '[ $rc -eq 0 ] && [ "$P0" -ge 0 ] 2>/dev/null && echo "$out" | grep -q "^reboot needed: "'
[ "${EXPECT_PENDING:-}" = 1 ] && check "3 old image: updates pending" '[ "$P0" -gt 0 ]'
out=$(echo no | sh "$S" apply 2>&1); rc=$?
if [ "$P0" -gt 0 ]; then
  check "4 answer no: exit 3, nothing installed" '[ $rc -eq 3 ] && [ ! -s "$UPDATE_LOG" ]'
fi
out=$(MIN_DISK_MB=99999999 ASSUME_YES=1 sh "$S" apply 2>&1); rc=$?
check "5 too little disk: refuses (exit 1)" '[ $rc -eq 1 ] && echo "$out" | grep -q "disk space"'
out=$(MIN_MEM_MB=99999999 ASSUME_YES=1 sh "$S" apply 2>&1); rc=$?
check "6 too little memory: refuses (exit 1)" '[ $rc -eq 1 ] && echo "$out" | grep -q "free memory"'
out=$(ASSUME_YES=1 sh "$S" apply 2>&1); rc=$?
echo "$out" | sed -n '/---8<---/,/---8<---/p' | sed 's/^/    /'
check "7 apply: exit 0, nothing pending after" '[ $rc -eq 0 ] && echo "$out" | grep -q "after: 0$"'
[ "$P0" -gt 0 ] && check "8 apply: log records the run and exit 0" 'grep -q "apply (" "$UPDATE_LOG" && grep -q "^=== exit 0" "$UPDATE_LOG"'
out=$(sh "$S" status 2>&1)
check "9 status after apply: pending 0" '[ "$(field pending)" = 0 ]'
out=$(ASSUME_YES=1 sh "$S" apply 2>&1); rc=$?
check "10 second apply: nothing to do" '[ $rc -eq 0 ] && echo "$out" | grep -q "Nothing to do"'
check "11 screen text fits 38 columns" '! sh "$S" bogus 2>&1 | awk "length > 38" | grep -q .'

echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
