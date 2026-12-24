#!/bin/bash
# shellcheck disable=SC2034,SC2016  # eval strings
# wiki/queue/2797.steps (#2797): installs read-firewall-rules.sh by
# sha256 and runs it once. The pin must match the script on this
# branch, and the run step must be on the approval-queue allowlist.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/wiki/queue/2797.steps
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
src=modules/firewall-read/read-firewall-rules.sh
dst=/usr/local/sbin/claude-read-firewall-rules
pin=$(awk -v s="$src" '$1=="gsu-file" && $2==s {print $4}' "$S")
ok "pin matches the script" '[ "$pin" = "$(sha256sum "$D/$src" | cut -d" " -f1)" ]'
ok "installs to $dst" "grep -q '^gsu-file $src $dst ' '$S'"
ok "runs it, no arguments" "grep -qx '$dst' '$S'"
ok "run step is allowlisted" "cat '$D/wiki/queue/allowlist.txt' '$D'/wiki/queue/allowlist.d/*.txt | grep -qxF '$dst'"
out=$(python3 -I "$D/tools/check-steps-pins" --root "$D" "$S" 2>&1); rc=$?
ok "check-steps-pins passes (rc $rc)" '[ $rc = 0 ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
