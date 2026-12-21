#!/bin/bash
# Tests for tests/harness (#1755): clock lib, fake gh, fake claude, run-scenario.
# The lease-expires scenario needs the hub stub (#1754); without it that part
# prints a skip line. Container mode is opt-in and not run here.
set -u
cd "$(dirname "$0")/.." || exit 1
H=tests/harness
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: got '$2' wanted '$3'"; fi; }

# --- clock lib
# shellcheck source=tests/harness/clock.sh
. $H/clock.sh
export HUB_CLOCK_FILE=$T/clock
clock_set 1000
clock_advance 15m; check "clock 15m" "$(clock_now)" 1900
clock_advance 2h;  check "clock 2h" "$(clock_now)" 9100
clock_advance 1d;  check "clock 1d" "$(clock_now)" 95500
clock_advance 5x 2>/dev/null; check "clock bad unit refused" "$?" 1
HARNESS_FREEZE_CLOCK=1 clock_advance 1d; check "clock freeze mutation" "$(clock_now)" 95500

# --- fake gh
export FAKE_GH_DIR=$T/g FAKE_GH_LOG=$T/gh.log; mkdir "$T/g"
echo '{"pr view 5 --json state": "{\"state\":\"OPEN\"}"}' > "$T/g/gh.json"
check "gh recorded read" "$($H/fake-gh pr view 5 --json state)" '{"state":"OPEN"}'
$H/fake-gh pr view 6 2>/dev/null; check "gh unknown read fails" "$?" 1
$H/fake-gh pr merge 5 2>/dev/null; check "gh write denied" "$?" 1
$H/fake-gh api -X DELETE repos/x/y 2>/dev/null; check "gh api DELETE denied" "$?" 1
$H/fake-gh api repos/x/y -f a=b 2>/dev/null; check "gh api -f denied" "$?" 1
echo "issue comment 5 --body hi" > "$T/g/gh-writes-allowed"
$H/fake-gh issue comment 5 --body hi; check "gh listed write ok" "$?" 0
check "gh log lines" "$(wc -l < "$T/gh.log")" 6
grep -q '^WRITE-DENIED pr merge 5' "$T/gh.log"; check "gh log names the denied write" "$?" 0

# --- fake claude (no hub steps here)
c() { FAKE_CLAUDE_SCRIPT=$T/s.json "$H/fake-claude" -p --output-format json go; }
echo '[{"say":"hi"},{"advance":"1h"}]' > "$T/s.json"
out=$(c); check "claude ok exit" "$?" 0
case $out in *'"is_error": false'*'"result": "hi"'*) ok "claude ok json";; *) bad "claude ok json: $out";; esac
check "claude advanced the fake clock" "$(clock_now)" 99100
echo '[{"say":"x"},{"exit":1}]' > "$T/s.json"
out=$(c); check "claude error exit" "$?" 1
case $out in *'"is_error": true'*) ok "claude error json";; *) bad "claude error json: $out";; esac
echo '[{"say":"x"},{"die":143}]' > "$T/s.json"
out=$(c); check "claude die exit" "$?" 143
check "claude die prints nothing" "$out" ""

# --- no scenario uses sleep
if grep -rwn 'sleep' $H/scenarios $H/clock.sh $H/fake-claude $H/fake-gh $H/runsteps.py; then bad "sleep found"; else ok "no sleep in scenarios or fakes"; fi

# --- the lease-expires scenario
$H/run-scenario lease-expires > "$T/out" 2>&1; rc=$?
if [ $rc = 77 ]; then
    echo "skip lease-expires: $(cat "$T/out")"
else
    check "lease-expires passes" "$rc" 0
    HARNESS_FREEZE_CLOCK=1 $H/run-scenario lease-expires > /dev/null 2>&1
    check "lease-expires fails when the clock never moves" "$?" 1
fi
[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
