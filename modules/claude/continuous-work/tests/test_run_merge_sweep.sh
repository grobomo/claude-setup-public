#!/usr/bin/env bash
# Tests for run-merge-sweep.sh (#1553): fake retarget and merge tools.
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/run-merge-sweep.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state PROJECT_DIR=$T/proj
export RETARGET_CMD=$T/retarget MERGE_CMD=$T/merge
L=$STATE_DIR/claude-work.log
printf '#!/bin/sh\necho retarget >> "%s/wo"\nexit "${RX:-0}"\n' "$T" > "$T/retarget"
printf '#!/bin/sh\necho merge >> "%s/wo"\nexit "${MX:-0}"\n' "$T" > "$T/merge"
chmod +x "$T/retarget" "$T/merge"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
sh "$S"; rc=$?
check "1 MERGE_SWEEP_ENABLED unset: nothing runs, exit 0" '[ $rc -eq 0 ] && [ ! -e "$T/wo" ]'
MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "2 enabled: retarget, then sweep, exit 0" '[ $rc -eq 0 ] && [ "$(tr "\n" " " < "$T/wo")" = "retarget merge " ]'
check "3 each step logs its time (not as a wake step)" 'grep -Eq "merge-sweep: step retarget: [0-9]+s rc 0$" "$L" && grep -Eq "merge-sweep: step sweep: [0-9]+s rc 0$" "$L" && ! grep -q "wake: step" "$L"'
rm -f "$T/wo"; RX=6 MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "4 retarget fails: logged, sweep still runs" '[ $rc -eq 0 ] && grep -q "retarget failed (rc 6)" "$L" && grep -q merge "$T/wo"'
MX=5 MERGE_SWEEP_ENABLED=1 sh "$S"; rc=$?
check "5 sweep fails: logged with rc, exit 0" '[ $rc -eq 0 ] && grep -Eq "step sweep: [0-9]+s rc 5$" "$L" && grep -q "merge sweep failed (rc 5)" "$L"'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
