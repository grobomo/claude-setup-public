#!/bin/bash
# Tests install-claude-statusline.sh on a temp settings.json.
# shellcheck disable=SC2016,SC2034
I=$(cd "$(dirname "$0")/.." && pwd)/install-claude-statusline.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_SETTINGS=$T/s.json
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
echo '{"hooks":{"Stop":[]}}' > "$T/s.json"
out=$(sh "$I" 2>&1); rc=$?
check "1 sets statusLine, keeps hooks" '[ $rc -eq 0 ] && grep -q show-claude-statusline.py "$T/s.json" && grep -q "\"Stop\"" "$T/s.json"'
out=$(sh "$I" 2>&1); rc=$?
check "2 re-run: already set" '[ $rc -eq 0 ] && [[ "$out" == *"already set"* ]]'
echo '{"statusLine":{"type":"command","command":"other"}}' > "$T/s.json"
out=$(sh "$I" 2>&1); rc=$?
check "3 a different one: refused, untouched" '[ $rc -eq 1 ] && grep -q "\"other\"" "$T/s.json"'
out=$(FORCE=1 sh "$I" 2>&1); rc=$?
check "4 FORCE=1 replaces; backup kept" '[ $rc -eq 0 ] && grep -q show-claude "$T/s.json" && grep -q "\"other\"" "$T/s.json.bak-statusline"'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
