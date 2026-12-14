#!/bin/bash
# Tests for check-token-inventory.py with a fake HOME, fake claude
# and fake gh. No network, no real credentials.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
H=$T/home; mkdir -p "$H/.ssh" "$H/.config/gh" "$H/.claude" "$H/.local/state"
cat > "$T/claude" <<'C'
#!/bin/sh
cat "$CLAUDE_STATUS"
C
cat > "$T/gh" <<'G'
#!/bin/sh
[ "$1" = auth ] && { [ -e "$GH_OUT" ] && exit 1; exit 0; }
for a; do case "$a" in body=*) printf '%s\n' "$a" >> "$BODY";; esac; done; echo "{}"
G
chmod +x "$T/claude" "$T/gh"
echo '{"loggedIn": true, "loginExpiresAt": "2027-01-04T05:34:36Z"}' > "$T/status"
export HOME=$H CLAUDE_BIN=$T/claude GH=$T/gh CLAUDE_STATUS=$T/status
export GH_OUT=$T/gh-out BODY=$T/body NOW=2026-12-09 STATE_DIR=$T/st
export TOKEN_INVENTORY=$T/inv.md
cat > "$T/inv.md" <<'I'
| name | kind | path | check | expires |
|---|---|---|---|---|
| Claude | cred | ~/.claude/.credentials.json | claude-auth | auto |
| gh | cred | ~/.config/gh/hosts.yml | gh-auth | unknown |
| key | cred | ~/.ssh/id_test | none | 2026-12-15 |
| cfg | ignore | ~/.config/x/*.env | none | - |
I
for f in .claude/.credentials.json .config/gh/hosts.yml .ssh/id_test; do : > "$H/$f"; chmod 600 "$H/$f"; done
mkdir -p "$H/.config/x"; : > "$H/.config/x/a.env"; : > "$H/.ssh/id_test.pub"
P="python3 -I $D/check-token-inventory.py"

out=$($P --all); rc=$?
check "1 date 6 days ahead: warns (WARN_DAYS 10)" '[ $rc -eq 1 ] && grep -q "key: expires 2026-12-15 (6 days): renew" <<<"$out"'
check "2 claude-auth expiry read from auth status" 'grep -q "Claude: expires 2027-01-04 (26 days)" <<<"$out"'
check "3 ignored glob and .pub not reported" '! grep -q "unlisted" <<<"$out"'
out=$(WARN_DAYS=3 $P); rc=$?
check "4 all fine: exit 0" '[ $rc -eq 0 ] && grep -q "no problems" <<<"$out"'
chmod 644 "$H/.ssh/id_test"; out=$(WARN_DAYS=3 $P)
check "5 mode 644 flagged" 'grep -q "key: ~/.ssh/id_test mode 644, want 600" <<<"$out"'
chmod 600 "$H/.ssh/id_test"; : > "$H/.config/api-token"
out=$(WARN_DAYS=3 $P)
check "6 unlisted token file flagged" 'grep -q "unlisted: ~/.config/api-token" <<<"$out"'
rm "$H/.config/api-token"; echo '{"loggedIn": false}' > "$T/status"
out=$(WARN_DAYS=3 $P)
check "7 Claude logged out: loud problem" 'grep -q "Claude is LOGGED OUT" <<<"$out"'
echo 'not json' > "$T/status"; out=$(WARN_DAYS=3 $P)
check "8 auth status broken: reported" 'grep -q "claude auth status failed" <<<"$out"'
echo '{"loggedIn": true, "loginExpiresAt": "2027-01-04T05:34:36Z"}' > "$T/status"
: > "$GH_OUT"; out=$(WARN_DAYS=3 $P)
check "9 gh logged out: reported" 'grep -q "gh is LOGGED OUT" <<<"$out"'
rm "$GH_OUT"; rm "$H/.config/gh/hosts.yml"; out=$(WARN_DAYS=3 $P)
check "10 missing file flagged" 'grep -q "gh: ~/.config/gh/hosts.yml is missing" <<<"$out"'
: > "$H/.config/gh/hosts.yml"; chmod 600 "$H/.config/gh/hosts.yml"
NOW=2026-12-20 $P --post o/r#5 >/dev/null
check "11 --post: problem posted once" '[ "$(grep -c "body=" "$BODY")" -eq 1 ] && grep -q "EXPIRED 2026-12-15" "$BODY"'
check "11b post starts with [L4 token-inventory] (#434)" 'grep -q "^body=\\[L4 token-inventory\\] Token check" "$BODY"'
NOW=2026-12-20 $P --post o/r#5 >/dev/null
check "12 same problems again: no second post" '[ "$(grep -c "body=" "$BODY")" -eq 1 ]'
WARN_DAYS=3 $P --post o/r#5 >/dev/null
check "13 fixed: posts all clear" '[ "$(grep -c "body=" "$BODY")" -eq 2 ] && grep -q "all clear again" "$BODY"'
out=$($P --post bad 2>&1); rc=$?
check "14 bad --post target: exit 2" '[ $rc -eq 2 ]'
grep -n "token" "$BODY" | grep -qv "Token check" && leak=1 || leak=0
check "15 posts carry no file contents" '[ $leak -eq 0 ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
