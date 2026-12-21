#!/bin/bash
# Tests for check-app-from-other-host: fake curl and fake gh on disk, no network.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# curl: exit 0 if file $T/up exists, else 22 (like -f on an HTTP error).
cat > "$T/curl" <<'C'
#!/bin/sh
[ -e "$UPFILE" ]
C
# gh: issues live in $T/open (one number). Logs every call.
cat > "$T/gh" <<'G'
#!/bin/sh
echo "$*" >> "$CALLS"
case "$*" in
  *"labels=app-down&state=open"*) [ -s "$OPEN" ] && cat "$OPEN"; exit 0 ;;
  *"/comments"*) exit 0 ;;
  *"-X PATCH"*) : > "$OPEN"; exit 0 ;;
  *"-X POST"*) echo 7 > "$OPEN"; exit 0 ;;
esac
G
chmod +x "$T/curl" "$T/gh"
printf 'APP_CHECK_URL=http://app.invalid:1/health\nAPP_CHECK_REPO=o/r\n' > "$T/conf"
export CURL="$T/curl" GH="$T/gh" UPFILE="$T/up" OPEN="$T/open" CALLS="$T/calls"
export APP_CHECK_CONF="$T/conf" APP_CHECK_STATE="$T/state"
run() { sh "$D/check-app-from-other-host" >"$T/out" 2>&1; }
npost() { grep -c 'repos/o/r/issues -X POST' "$T/calls"; }
nclose() { grep -c 'state=closed' "$T/calls"; }
: > "$T/calls"; : > "$T/open"

touch "$T/up"; run
check "ok: no gh call" '[ ! -s "$T/calls" ]'
rm "$T/up"; run
check "one fail: no issue" '[ ! -s "$T/calls" ]'
touch "$T/up"; run
check "flap (fail, ok): no issue, count reset" '[ ! -s "$T/calls" ] && [ ! -e "$T/state/fails" ]'
rm "$T/up"; run; run
check "fail-fail: exactly one issue opened" '[ "$(npost)" = 1 ] && [ -s "$T/open" ]'
check "issue has the app-down label" 'grep -q "labels\[\]=app-down" "$T/calls"'
run; run
check "still down: no second issue" '[ "$(npost)" = 1 ]'
touch "$T/up"; run
check "recover: exactly one close" '[ "$(nclose)" = 1 ] && [ ! -s "$T/open" ]'
run
check "ok again: no second close" '[ "$(nclose)" = 1 ]'
rm "$T/up"; run; run
check "second outage: new issue" '[ "$(npost)" = 2 ]'
# State lost while the issue is open: no duplicate.
rm -rf "$T/state"; run; run
check "state lost, issue open: no duplicate" '[ "$(npost)" = 2 ]'
rm -f "$T/conf"
sh "$D/check-app-from-other-host" >/dev/null 2>&1; check "missing config: exit 1" '[ $? -eq 1 ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
