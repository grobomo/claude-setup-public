#!/usr/bin/env bash
# #1241: "$ gsu-totp TEXT" in claude-sudo-window.sh. Tests the totp
# block (cut out by its begin/end markers) with the real approve.py
# and totp-verify.py, a test secret in a temp root, no real secret,
# no root. Clock fixed: RFC 6238 time 59 -> code 287082.
# Usage: bash tests/test_gsu_totp.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HERE/claude-sudo-window.sh}
LIB=$(cd "$HERE/../../security/totp" && pwd)
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/var"; chmod 755 "$T/var"
echo GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ > "$T/secret"; chmod 600 "$T/secret"
sed -n '/^# --- totp begin/,/^# --- totp end/p' "$SRC" > "$T/block.sh"
check "0 totp block found in the script" '[ "$(wc -l < "$T/block.sh")" -gt 20 ] && grep -q "^totp_step()" "$T/block.sh"'
# shellcheck disable=SC1091
. "$T/block.sh"
TOTP_ARGS_GLOBAL=--no-owner-check; TOTP_ARGS_CONFIRM=--stdin
TOTP_ARGS_REQUEST="--notify-file $T/nonotify"
export APPROVE_NOW=59 TOTP_NOW=59
# step ID CODE [SECRET]: one gsu-totp step, the code on stdin

out=$(totp_step "$LIB" "$T/secret" "$T/var" a1 "text a1" <<< 287082 2>&1); rc=$?
check "1 good code passes" '[ $rc = 0 ] && [[ "$out" == *"accepted"* ]]'
out=$(totp_step "$LIB" "$T/secret" "$T/var" a2 "text a2" <<< 287082 2>&1); rc=$?
check "2 replay of the same code refused" '[ $rc = 1 ] && [[ "$out" == *"TOTP refused"* ]]'
out=$(totp_step "$LIB" "$T/secret" "$T/var" a3 "text a3" <<< 000000 2>&1); rc=$?
check "3 wrong code refused" '[ $rc = 1 ] && [[ "$out" == *"TOTP refused"* ]]'
out=$(totp_step "$LIB" "$T/secret" "$T/var" a4 "text a4" < /dev/null 2>&1); rc=$?
check "4 no code (EOF) refused" '[ $rc = 1 ]'
out=$(totp_step "$LIB" "$T/none" "$T/var" a5 "text a5" <<< 287082 2>&1); rc=$?
check "5 missing secret: TOTP not installed" '[ $rc = 1 ] && [[ "$out" == *"TOTP not installed"* ]]'
out=$(totp_step "$T/nolib" "$T/secret" "$T/var" a6 "text a6" <<< 287082 2>&1); rc=$?
check "6 missing tool: TOTP not installed" '[ $rc = 1 ] && [[ "$out" == *"TOTP not installed"* ]]'
check "7 consumed: one use, no record left" '[ ! -f "$T/var/a1.ok" ] && [ -f "$T/var/a1.ok.used" ]'

P=$T/plan
g() { printf '%s\n' "$@" > "$P"; out=$(totp_unguarded "$P"); }
g '$ sudo tee /etc/sudoers.d/x'
check "8 sudo line on sudoers, no gsu-totp: refused" '[ -n "$out" ]'
g '$ gsu-run visudo -c' 
check "9 gsu-run visudo, no gsu-totp: refused" '[ -n "$out" ]'
g '$ gsu-totp ok' '$ gsu-run cp a /etc/sudoers.d/x'
check "10 gsu-totp before the step: accepted" '[ -z "$out" ]'
g '$ gsu-run cp a /etc/sudoers.d/x' '$ gsu-totp ok'
check "11 gsu-totp AFTER a gsu-run boundary step: refused" '[ -n "$out" ]'
g '$ gsu-totp ok' '$ sudo cat /etc/sudoers'
check "12 gsu-totp guards a later sudo line" '[ -z "$out" ]'
g '$ sudo cat /etc/sudoers' '$ gsu-totp ok'
check "13 sudo line listed before gsu-totp still guarded" '[ -z "$out" ]'
g '$ gsu-run git push origin x'
check "14 publishing (git push) needs gsu-totp" '[ -n "$out" ]'
g '$ gsu-run cat /etc/claude-approve/secret'
check "15 touching the TOTP secret needs gsu-totp" '[ -n "$out" ]'
g '$ gsu-run dnf -y upgrade' '$ gsu-pause hi' '$ gsu-important sudoers is only text here'
check "16 plain plan: no gsu-totp needed" '[ -z "$out" ]'
g '$ gsu-totp pairing test'
check "17 pairing-test plan (only gsu-totp): fine" '[ -z "$out" ]'
g '# $ gsu-run visudo' 'note: sudoers'
check "18 comment/prose lines are not steps" '[ -z "$out" ]'
