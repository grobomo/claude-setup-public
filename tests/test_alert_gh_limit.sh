#!/usr/bin/env bash
# Tests #1582: tools/alert-gh-limit raises one alarm per quota window.
# Fake check and fake secretary; NOW and STATE_DIR in a temp dir.
# Usage: bash tests/test_alert_gh_limit.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/st SECRETARY_CMD="$T/sec" GH_LIMIT_CHECK="$T/chk"
printf '#!/bin/sh\necho "$@" >> %s/calls\n[ -f %s/fail ] && exit 1\nexit 0\n' "$T" "$T" > "$T/sec"
chmod +x "$T/sec"
setchk() { printf '#!/bin/sh\ncat <<X\n%s\nX\nexit 1\n' "$1" > "$T/chk"; chmod +x "$T/chk"; }
run() { NOW=$1 python3 -I "$ROOT/tools/alert-gh-limit"; }
n() { [ -f "$T/calls" ] && wc -l < "$T/calls" || echo 0; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (calls=$(n))"; fail=$((fail+1)); fi; }
REST="WARN: REST core remaining 100 of 5000 (under 10%), resets 14:03; top caller last hour: x (9 calls)"
REST2=${REST/14:03/15:03}
D=$(date -d '2026-12-19 14:00' +%s)
setchk "ok: fine"; run "$D" >/dev/null
check "no warn, no alarm" '[ "$(n)" = 0 ]'
setchk "$REST"; run "$D" >/dev/null
check "first WARN raises one alarm" '[ "$(n)" = 1 ] && grep -q "^add-local alert" "$T/calls"'
run $((D+600)) >/dev/null; run $((D+1200)) >/dev/null
check "same window, 3 ticks: still one alarm" '[ "$(n)" = 1 ]'
setchk "$REST2"; run $((D+3700)) >/dev/null
check "new window (new reset time): second alarm" '[ "$(n)" = 2 ]'
setchk "WARN: could not read gh api rate_limit"; touch "$T/fail"; run "$D" >/dev/null
check "failed send is not recorded" '[ "$(n)" = 3 ]'
rm "$T/fail"; run $((D+60)) >/dev/null
check "failed send is retried next tick" '[ "$(n)" = 4 ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
