#!/bin/bash
# Tests for install-security-guard.sh and the heartbeat check (#258).
# Fake HOME, no systemctl, no network.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
HC="$D"/../health-checks/checks/check-security-guard-heartbeat.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export HOME=$T/home GUARD_STATE=$T/st GUARD_NO_SYSTEMCTL=1
export GUARD_ANCHOR_FILE=$T/no-anchor-file  # #1053: never read the real one
mkdir -p "$HOME" "$GUARD_STATE"
echo '{"entries":{}}' > "$GUARD_STATE/baseline.json"
A=$(sha256sum "$GUARD_STATE/baseline.json" | cut -d' ' -f1)
I="sh $D/install-security-guard.sh"
ENV=$HOME/.config/claude-setup/security-guard.env

# --- installer ---
out=$($I 2>&1); rc=$?
check "1 no args: refused" '[ $rc -eq 1 ] && [ ! -e "$ENV" ]'
out=$($I abc o/r#1 2>&1); rc=$?
check "2 short anchor: refused" '[ $rc -eq 1 ] && [ ! -e "$ENV" ]'
out=$($I "$A" o/r 2>&1); rc=$?
check "3 report without #N: refused" '[ $rc -eq 1 ] && [ ! -e "$ENV" ]'
out=$($I "$(printf 1%.0s $(seq 64))" o/r#1 2>&1); rc=$?
check "4 anchor that is not the baseline hash: refused" '[ $rc -eq 1 ] && grep -q "not the anchor" <<<"$out" && [ ! -e "$ENV" ]'
out=$($I "$A" o/r#1 2>&1); rc=$?
check "5 good anchor: env + units written" '[ $rc -eq 0 ] && grep -q "^GUARD_ANCHOR=$A\$" "$ENV" && grep -q "^GUARD_REPORT=o/r#1\$" "$ENV" && [ -f $HOME/.config/systemd/user/login-alerts.timer ] && [ ! -e $HOME/.config/systemd/user/run-security-guard.timer ]'
check "6 env file is mode 600" '[ "$(stat -c %a "$ENV")" = 600 ]'
out=$($I "$A" o/r#1 2>&1); rc=$?
check "7 re-run is safe" '[ $rc -eq 0 ]'
rm "$GUARD_STATE/baseline.json"
out=$($I "$A" o/r#1 2>&1); rc=$?
check "8 no baseline: refused" '[ $rc -eq 1 ] && grep -q "no baseline" <<<"$out"'
echo '{"entries":{}}' > "$GUARD_STATE/baseline.json"

# --- units are wired to the real script ---
U=$D/../ssh-login-alert/login-alerts.service
check "9 login-alerts runs the checker job with env, chats, report (#1948)" 'grep -q "run-security-guard 900 .*security-guard.env.*check-security-drift.py check --report .*GUARD_REPORT.* --chats " "$U" && grep -q "^OnFailure=" "$U"'
check "10 job cadence is 15 min (900 s)" 'grep -q "\"run-security-guard 900 " "$U"'

# --- heartbeat check ---
export GUARD_ENV=$T/none
out=$(sh "$HC" 2>&1); rc=$?
check "11 not installed: ok, says so" '[ $rc -eq 0 ] && grep -q "not installed" <<<"$out"'
export GUARD_ENV=$ENV; rm -f "$GUARD_STATE/last-run"
out=$(sh "$HC" 2>&1); rc=$?
check "12 installed, never ran: fail" '[ $rc -eq 1 ] && grep -q "never ran" <<<"$out"'
echo "$(date +%s) 0" > "$GUARD_STATE/last-run"
out=$(sh "$HC" 2>&1); rc=$?
check "13 fresh last-run: ok" '[ $rc -eq 0 ] && grep -q "ran [0-9]*s ago" <<<"$out"'
echo "$(( $(date +%s) - 4000 )) 0" > "$GUARD_STATE/last-run"
out=$(sh "$HC" 2>&1); rc=$?
check "14 last-run older than 1 h: fail" '[ $rc -eq 1 ] && grep -q "last ran" <<<"$out"'
out=$(sh "$HC" 5000 2>&1); rc=$?
check "15 max age argument is honoured" '[ $rc -eq 0 ]'
echo "garbage" > "$GUARD_STATE/last-run"
out=$(sh "$HC" 2>&1); rc=$?
check "16 garbage last-run: fail (no fail-open)" '[ $rc -eq 1 ] && grep -q unreadable <<<"$out"'
: > "$GUARD_STATE/last-run"
out=$(sh "$HC" 2>&1); rc=$?
check "17 empty last-run: fail" '[ $rc -eq 1 ]'
check "18 health-checks.conf lists the check" 'grep -q "^security-guard .*check-security-guard-heartbeat.sh" "$D"/../health-checks/checks.conf'
# the check script is named in checks.conf and exists + executable
check "19 listed check script is executable" '[ -x $HC ]'

# empty GUARD_REPORT (as systemd expands it) must not break arg parsing
out=$(GUARD_ANCHOR=$A python3 -I "$D/check-security-drift.py" check --report "" --chats "$T/none" 2>&1); rc=$?
check "20 empty --report parses (exit 1 findings, not 2 usage)" '[ $rc -eq 1 ] && ! grep -q "unknown arg" <<<"$out"'

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
