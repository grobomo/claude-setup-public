#!/bin/bash
# #4667: `secretary next` for a chat item prints the one-card-per-task
# hint; other kinds do not. Fake gh, temp DB, no network.
# shellcheck disable=SC2016,SC2034  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "{}"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
S=$ROOT/tools/secretary
$S add-local chat "chat about #1199: vps" $'User: fix the vps' >/dev/null
out=$($S next 2>&1)
check "H1 chat item: hint printed" '[[ "$out" == *"board add Now"*"(part of #N)"*"--manager"* ]]'
export SECRETARY_DB=$T/s2.db
$S add-local alert "disk" "disk full" >/dev/null
out=$($S next 2>&1)
check "H2 alert item: no hint" '[[ "$out" != *"board add Now"* ]]'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
