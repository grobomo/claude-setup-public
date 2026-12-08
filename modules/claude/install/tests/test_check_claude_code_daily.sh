#!/bin/bash
# Tests for check-claude-code-daily.sh with a fake verify script.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd); C=${1:-$D/check-claude-code-daily.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/v"; echo bin > "$T/v/1.2.3"; ln -s "$T/v/1.2.3" "$T/claude"
printf '#!/bin/sh\necho "$1" > %s/arg\ncat %s/msg; exit $(cat %s/rc)\n' "$T" "$T" "$T" > "$T/verify"
export VERIFY=$T/verify CLAUDE_LINK=$T/claude STATE_DIR=$T/st
run() { echo "$2" > "$T/msg"; echo "$1" > "$T/rc"; sh "$C"; }
run 0 "verified: Claude Code 1.2.3"; rc=$?
check "1 verified: no alert, stamp written, real file checked" '[ $rc -eq 0 ] && [ ! -e $T/st/ALERT-claude-binary ] && grep -q "verified" $T/st/claude-code-verified && [ "$(cat $T/arg)" = "$T/v/1.2.3" ]'
run 3 "could not check: download failed"
check "2 download failed: log only, no alert" '[ ! -e $T/st/ALERT-claude-binary ] && grep -q "download failed" $T/st/claude-work.log'
run 1 "NOT VERIFIED: SHA256 differs"
check "3 mismatch: ALERT file with the reason" 'grep -q "NOT VERIFIED: SHA256 differs" $T/st/ALERT-claude-binary && grep -q "ALERT" $T/st/claude-work.log'
run 0 "verified: Claude Code 1.2.3"
check "4 alert stays until cleared by a person/Claude" '[ -e $T/st/ALERT-claude-binary ]'
run 2 "unknown version"
check "5 usage error is also an alert (never silent)" 'grep -q "unknown version" $T/st/ALERT-claude-binary'
rm -f "$T/claude"; out=$(sh "$C"); rc=$?
check "6 no binary: logged, exit 0" '[ $rc -eq 0 ] && grep -q "no binary" $T/st/claude-work.log'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
