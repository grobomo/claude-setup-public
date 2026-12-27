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
if [ -e "$CLAUDE_STATUS.tok" ] && [ -z "$CLAUDE_CODE_OAUTH_TOKEN" ]; then
  echo '{"loggedIn": false}'; exit 0   # logged in only with the setup-token loaded
fi
if [ -e "$CLAUDE_STATUS.tok" ]; then cat "$CLAUDE_STATUS.tok"; else cat "$CLAUDE_STATUS"; fi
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
export TOKEN_INVENTORY=$T/inv.md WORKER_USERS=
# Fake sudo for tools/as-worker: drops "-n -u USER --", runs the
# command with WSTATUS_USER set, so fake claude reads that user's file.
cat > "$T/sudo" <<'S'
#!/bin/sh
u=$3; shift 4
[ -e "$WSTATUS_DIR/deny-$u" ] && { echo "sudo: denied" >&2; exit 1; }
[ -d "$WSTATUS_DIR/home-$u" ] && export HOME=$WSTATUS_DIR/home-$u
CLAUDE_STATUS=$WSTATUS_DIR/$u exec "$@"
S
chmod +x "$T/sudo"; mkdir -p "$T/ws"
export AS_WORKER_SUDO=$T/sudo AS_WORKER_LOG=$T/as.log WSTATUS_DIR=$T/ws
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
echo '{"loggedIn": true, "loginExpiresAt": "2026-12-14T00:00:00Z"}' > "$T/ws/claude3"
echo '{"loggedIn": true, "loginExpiresAt": "2027-01-08T00:00:00Z"}' > "$T/ws/claude4"
echo '{"loggedIn": false}' > "$T/ws/claude8"
: > "$T/ws/deny-claude6"
out=$(WORKER_USERS="claude3 claude4 claude8 claude6" $P --all); rc=$?
check "16 worker 5 days from expiry: problem" '[ $rc -eq 1 ] && grep -q "PROBLEM: claude3 login: expires 2026-12-14 (5 days): renew" <<<"$out"'
check "17 worker 30 days out: fine" 'grep -q "^claude4 login: expires 2027-01-08 (30 days)" <<<"$out" && ! grep -q "PROBLEM: claude4" <<<"$out"'
check "18 worker logged out: problem" 'grep -q "PROBLEM: claude8 login: claude8 is LOGGED OUT" <<<"$out"'
check "19 unreadable worker: skipped info, not a problem" 'grep -q "^claude6 login: skipped (" <<<"$out" && ! grep -q "PROBLEM: claude6" <<<"$out"'
check "20 as-worker logged each run" '[ "$(grep -c "token-inventory" "$T/as.log")" -eq 8 ]'
out=$(WORKER_USERS="claude4 root" WARN_DAYS=3 $P); rc=$?
check "21 fine worker, bad name ignored: exit 0" '[ $rc -eq 0 ] && grep -q "no problems" <<<"$out"'
# #3503: claude7 logs in only with the setup-token loaded (file mtime 2026-01-10)
W7=$T/ws/home-claude7/.config/claude-setup; mkdir -p "$W7"
echo secret-value > "$W7/claude-oauth-token"; chmod 600 "$W7/claude-oauth-token"
touch -d 2026-01-10T12:00:00 "$W7/claude-oauth-token"
echo '{"loggedIn": false}' > "$T/ws/claude7"
echo '{"loggedIn": true}' > "$T/ws/claude7.tok"
out=$(WORKER_USERS="claude7" WARN_DAYS=3 $P --all); rc=$?
check "22 setup-token worker: not LOGGED OUT, expiry mtime + 365 days" '[ $rc -eq 0 ] && ! grep -q "LOGGED OUT" <<<"$out" && grep -q "^claude7 login: expires 2027-01-10 (32 days)" <<<"$out"'
check "22b token value never printed" '! grep -q secret-value <<<"$out"'
out=$(WORKER_USERS="claude3 claude7" RENEW_GROUPS="A=claude3,claude7 B=claude7,claude9 C=claude8,claude9" $P --all)
check "23 renewal batch: 5 days before first expiry" 'grep -q "^renewal batches:" <<<"$out" && grep -q "^  A: renew by 2026-12-09 (claude3 2026-12-14, claude7 2027-01-10)" <<<"$out"'
check "23b group with one known member is due from it" 'grep -q "^  B: renew by 2027-01-05 (claude7 2027-01-10, claude9 unknown (not on this host))" <<<"$out"'
check "23c group with no known member: unknown" 'grep -q "^  C: due unknown (claude8 unknown (not on this host), claude9 unknown (not on this host))" <<<"$out"'
out=$(WORKER_USERS="claude7" $P --all)
check "23d default groups A B C printed" 'grep -q "^  A: " <<<"$out" && grep -q "^  C: " <<<"$out"'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
