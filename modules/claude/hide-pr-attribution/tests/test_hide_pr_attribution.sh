#!/bin/bash
# shellcheck disable=SC2034  # vars are read in eval'd check strings
# Tests install-hide-pr-attribution.sh (fake CLAUDE_DIR only).
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/install-hide-pr-attribution.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export CLAUDE_DIR=$T/c; mkdir -p "$T/c"; S=$T/c/settings.json
J() { python3 -I -c "import json,sys;d=json.load(open('$S'));print($1)"; }
echo '{"env":{"X":"1"},"attribution":{"commit":"Co-Authored-By: Z"}}' > "$S"
out=$(sh "$I" 2>&1); rc=$?
check "1 sets pr empty, keeps commit and env" '[ $rc -eq 0 ] && [ "$(J "d[\"attribution\"][\"pr\"]==\"\" and d[\"attribution\"][\"commit\"]==\"Co-Authored-By: Z\" and d[\"env\"][\"X\"]==\"1\"")" = True ]'
cp "$S" "$T/before"; rm -f "$S.bak-hide-pr-attribution"
out=$(sh "$I" 2>&1); rc=$?
check "2 re-run: unchanged, no backup" '[ $rc -eq 0 ] && cmp -s "$S" "$T/before" && [ ! -e "$S.bak-hide-pr-attribution" ] && [[ "$out" == *already* ]]'
printf '{"attribution":{"pr":""},  "a":1}' > "$S"; cp "$S" "$T/before"
out=$(sh "$I" 2>&1)
check "3 hand-set file kept byte for byte" 'cmp -s "$S" "$T/before"'
echo '{"attribution":{"pr":"x"}}' > "$S"
out=$(sh "$I" 2>&1)
check "4 non-empty pr replaced, backup made" '[ "$(J "d[\"attribution\"][\"pr\"]==\"\"")" = True ] && [ -e "$S.bak-hide-pr-attribution" ]'
rm "$S"; out=$(sh "$I" 2>&1)
check "5 no settings file: created" '[ "$(J "d")" = "{'"'attribution'"': {'"'pr'"': '"''"'}}" ]'
echo '{"attribution":"str"}' > "$S"; out=$(sh "$I" 2>&1); rc=$?
check "6 attribution not an object: refused" '[ $rc -eq 1 ] && grep -q str "$S"'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
