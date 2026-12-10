#!/bin/bash
# Tests for make-token-audit-rules.py (#99): fake HOME + inventory.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export HOME=$T/h TOKEN_INVENTORY=$T/inv.md
M="python3 -I $D/make-token-audit-rules.py"
U=$(id -u)
cat > "$T/inv.md" <<'I'
| name | kind | path | check | expires |
|---|---|---|---|---|
| Claude | cred | ~/.claude/.credentials.json | claude-auth | auto |
| key | cred | ~/.ssh/id_test | none | 2026-12-15 |
| api | cred | - | none | unknown |
| cfg | ignore | ~/.config/x/*.env | none | - |
I
out=$($M 2>&1); rc=$?
check "1 ok exit 0" '[ $rc -eq 0 ]'
check "2 two rules per cred file (4)" '[ "$(grep -c "^-a always" <<<"$out")" = 4 ]'
check "3 read rule skips owner" 'grep -qx -- "-a always,exit -F arch=b64 -F path=$HOME/.ssh/id_test -F perm=r -F uid!=$U -k tokenread" <<<"$out"'
check "4 write rule for all users" 'grep -qx -- "-a always,exit -F arch=b64 -F path=$HOME/.claude/.credentials.json -F perm=wa -k tokenwrite" <<<"$out"'
check "5 ignore rows and no-path rows skipped" '! grep -q "\.env\|path=-" <<<"$out"'
echo '| bad | cred | ~/a b/c | none | - |' >> "$T/inv.md"
out=$($M 2>&1); rc=$?
check "6 path with space refused, exit 1" '[ $rc -eq 1 ] && grep -q "unsafe path" <<<"$out"'
printf '| name | kind | path | check | expires |\n' > "$T/inv.md"
out=$($M 2>&1); rc=$?
check "7 no cred rows: exit 1" '[ $rc -eq 1 ] && grep -q "no cred paths" <<<"$out"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
