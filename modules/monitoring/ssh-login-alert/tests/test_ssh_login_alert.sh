#!/bin/bash
# Tests for post-ssh-logins.py with a fake journalctl (JSON lines from a
# file, --after-cursor and -n 1 supported) and a fake gh. No network.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/journalctl" <<'J'
#!/usr/bin/env python3
import os, sys
lines = open(os.environ["FJ"]).read().splitlines()
a = sys.argv[1:]
if "-n" in a:
    print(lines[-1] if lines else ""); sys.exit(0)
cur = [x.split("=", 1)[1] for x in a if x.startswith("--after-cursor=")]
if cur:
    import json
    idx = [i for i, l in enumerate(lines) if json.loads(l)["__CURSOR"] == cur[0]]
    lines = lines[idx[0] + 1:] if idx else lines
print("\n".join(lines))
J
cat > "$T/gh" <<'G'
#!/bin/sh
[ -e "$FGHFAIL" ] && { echo "HTTP 502" >&2; exit 1; }
printf "%s" "$*" | tr "\n" "~" >> "$POSTS"; echo >> "$POSTS"; echo "{}"
G
chmod +x "$T/journalctl" "$T/gh"
export JOURNALCTL=$T/journalctl GH=$T/gh FJ=$T/j POSTS=$T/posts FGHFAIL=$T/fail \
  ALERT_REPO=o/priv ALERT_ISSUE=3 STATE=$T/cursor TZ=UTC
n=0
add() {  # add "MESSAGE"
  n=$((n+1)); printf '{"__CURSOR":"c%s","__REALTIME_TIMESTAMP":"%s000000","MESSAGE":"%s"}\n' "$n" "$((1796700000+n*60))" "$1" >> "$FJ"
}
P="python3 -I $D/post-ssh-logins.py"
add "Server listening on 0.0.0.0 port 22."
out=$($P); rc=$?
check "1 first run: baseline only, nothing posted" '[ $rc -eq 0 ] && [[ "$out" == *baseline* ]] && [ ! -s "$POSTS" ] && [ "$(cat "$STATE")" = c1 ]'
add "Invalid user bob from 203.0.113.9 port 4000"
add "Failed password for invalid user bob from 203.0.113.9 port 4000 ssh2"
add "Accepted publickey for alice from 198.51.100.7 port 5000 ssh2: ED25519 SHA256:abcdefghijk"
out=$($P); rc=$?
check "2 one accepted key login: one comment, details, @owner, [claude] mark" '[ $rc -eq 0 ] && [ "$(wc -l < "$POSTS")" = 1 ] && grep -q "repos/o/priv/issues/3/comments" "$POSTS" && grep -q "alice" "$POSTS" && grep -q "198.51.100.7" "$POSTS" && grep -q "publickey" "$POSTS" && grep -q "@o" "$POSTS" && grep -q "body=\[claude\]" "$POSTS"'
check "3 failed and invalid attempts are not posted" '! grep -q "bob" "$POSTS"'
check "4 cursor moved to the last line read" '[ "$(cat "$STATE")" = c4 ]'
out=$($P); rc=$?
check "5 nothing new: nothing posted" '[ $rc -eq 0 ] && [ "$(wc -l < "$POSTS")" = 1 ]'
add "Accepted publickey for alice from 198.51.100.7 port 5001 ssh2: ED25519 SHA256:abcdefghijk"
add "Accepted publickey for alice from 198.51.100.8 port 5002 ssh2: ED25519 SHA256:abcdefghijk"
out=$($P)
check "6 two logins in one minute: ONE comment with both" '[ "$(wc -l < "$POSTS")" = 2 ] && tail -n 1 "$POSTS" | grep -q "198.51.100.8" && tail -n 1 "$POSTS" | grep -q "2 SSH logins"'
add "Accepted password for alice from 192.0.2.5 port 6000 ssh2"
out=$($P)
check "7 password login: loud warning (key-only should forbid it)" 'tail -n 1 "$POSTS" | grep -q "PASSWORD"'
add "Accepted publickey for alice from 198.51.100.7 port 5003 ssh2: ED25519 SHA256:abcdefghijk"
touch "$FGHFAIL"; out=$($P 2>&1); rc=$?
check "8 GitHub down: exit 1, cursor NOT moved (retried next run)" '[ $rc -eq 1 ] && [ "$(cat "$STATE")" = c7 ]'
rm -f "$FGHFAIL"; out=$($P); rc=$?
check "9 GitHub back: the missed login is posted" '[ $rc -eq 0 ] && tail -n 1 "$POSTS" | grep -q "port 5003\|198.51.100.7" && [ "$(cat "$STATE")" = c8 ]'
out=$(ALERT_ISSUE='' $P 2>&1); rc=$?
check "10 no config: clear error, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *ALERT_ISSUE* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
