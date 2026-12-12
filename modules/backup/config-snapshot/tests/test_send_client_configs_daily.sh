#!/bin/sh
# Tests for send-client-configs-daily.sh (#48). A stub sender counts
# calls; no network.
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/send-client-configs-daily.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
cp "$S" "$T/daily.sh"
# stub sender: count calls, exit with $STUB_RC
cat > "$T/send-client-configs.sh" <<'X'
echo "args: $*"; echo x >> "$CALLS"; exit "${STUB_RC:-0}"
X
export HOME="$T/home" STATE="$T/st" CALLS="$T/calls"
mkdir -p "$HOME"
n() { wc -l < "$CALLS" 2>/dev/null | tr -d ' ' || echo 0; }
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
sh "$T/daily.sh" >/dev/null 2>&1; rc=$?
check "1 no host: exit 2" '[ $rc -eq 2 ]'
STUB_RC=0 sh "$T/daily.sh" myhost .vimrc; rc=$?
check "2 first open: sends, stamps today" '[ $rc -eq 0 ] && [ "$(n)" = 1 ] && [ "$(cat $STATE/client-configs-sent)" = "$(date +%Y-%m-%d)" ] && grep -q "args: myhost .vimrc" $STATE/client-configs.log'
STUB_RC=0 sh "$T/daily.sh" myhost; rc=$?
check "3 second open same day: no send" '[ $rc -eq 0 ] && [ "$(n)" = 1 ]'
echo 2000-01-01 > "$STATE/client-configs-sent"
out=$(STUB_RC=1 sh "$T/daily.sh" myhost 2>&1); rc=$?
check "4 old stamp + failure: exit 1, says so, stamp kept old" '[ $rc -eq 1 ] && [ "$(n)" = 2 ] && echo "$out" | grep -q "send failed" && [ "$(cat $STATE/client-configs-sent)" = 2000-01-01 ]'
STUB_RC=1 sh "$T/daily.sh" myhost 2>/dev/null
check "5 after failure: retries next open" '[ "$(n)" = 3 ]'
i=0; while [ $i -lt 120 ]; do echo 2000-01-01 > "$STATE/client-configs-sent"; STUB_RC=0 sh "$T/daily.sh" h >/dev/null; i=$((i+1)); done
check "6 log stays short (<=200 lines)" '[ "$(wc -l < $STATE/client-configs.log)" -le 200 ]'
if command -v timeout >/dev/null; then
  printf 'sleep 30\n' > "$T/send-client-configs.sh"
  echo 2000-01-01 > "$STATE/client-configs-sent"
  s0=$(date +%s); SEND_TIMEOUT=1 sh "$T/daily.sh" h 2>/dev/null; rc=$?
  check "7 hung send: stopped by timeout, exit 1" '[ $rc -eq 1 ] && [ $(( $(date +%s) - s0 )) -lt 10 ]'
fi
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
