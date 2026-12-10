#!/bin/bash
# Tests set-claude-token-saving-env.sh on a temp settings.json.
# shellcheck disable=SC2016,SC2034
I=$(cd "$(dirname "$0")/.." && pwd)/set-claude-token-saving-env.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_SETTINGS=$T/s.json
K=CLAUDE_CODE_AUTO_COMPACT_WINDOW
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
jv() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("env",{}).get(sys.argv[2],"-"), "Stop" in d.get("hooks",{}), d.get("env",{}).get("X","-"))' "$1" "$K"; }
echo '{"hooks":{"Stop":[]},"env":{"X":"1"}}' > "$T/s.json"
out=$(sh "$I" 2>&1); rc=$?
check "1 sets 120000; keeps hooks and other env" '[ $rc -eq 0 ] && [ "$(jv "$T/s.json")" = "120000 True 1" ]'
out=$(sh "$I" 2>&1); rc=$?
check "2 re-run: already set" '[ $rc -eq 0 ] && [[ "$out" == *"already 120000"* ]]'
echo "{\"env\":{\"$K\":\"150000\"}}" > "$T/s.json"
out=$(sh "$I" 2>&1); rc=$?
check "3 a different value: refused, untouched" '[ $rc -eq 1 ] && grep -q 150000 "$T/s.json"'
out=$(FORCE=1 sh "$I" 2>&1); rc=$?
check "4 FORCE=1 replaces; backup kept" '[ $rc -eq 0 ] && grep -q 120000 "$T/s.json" && grep -q 150000 "$T/s.json.bak-token-env"'
rm -f "$T/s.json"
out=$(COMPACT_WINDOW=100000 sh "$I" 2>&1); rc=$?
check "5 no file: created; COMPACT_WINDOW override" '[ $rc -eq 0 ] && grep -q "\"100000\"" "$T/s.json"'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
