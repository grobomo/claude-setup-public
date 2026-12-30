#!/bin/bash
# #4258: a bare 3+ digit number in the user's words names the card
# for the #4148 new-chat check. Fake gh, temp DB, no network.
# shellcheck disable=SC2016,SC2034  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "{}"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
S=$ROOT/tools/secretary
add() { $S add-local chat "$1" "$2" | sed -n 's/.*item //p'; }
say() { out=$($S say --no-ask "o/r#$2" --item "$1" 'Noted.' 2>&1); rc=$?; }
W=$(add "chat (new issue?): a" $'User: work on 1199\nReceptionist: ok')
P=$(add "chat (new issue?): b" $'User: progress on 1199\nReceptionist: ok')
L=$(add "chat (new issue?): c" $'User: see 11990 and v1.1199 and a/1199/x\nReceptionist: ok')
E2=$(add "chat (new issue?): d" $'User: how is 1199?\nReceptionist: ok')
say "$W" 1199; check "B1 'work on 1199' passes" '[ $rc -eq 0 ]'
say "$P" 1199; check "B2 'progress on 1199' passes" '[ $rc -eq 0 ]'
say "$E2" 1199; check "B3 '1199?' passes" '[ $rc -eq 0 ]'
say "$W" 1200; check "B4 other number 1200 refused" '[ $rc -eq 2 ]'
say "$P" 119; check "B5 119 not inside 1199: refused" '[ $rc -eq 2 ]'
say "$L" 1199; check "B6 11990, v1.1199, path: refused" '[ $rc -eq 2 ]'
say "$L" 11990; check "B7 11990 named: passes" '[ $rc -eq 0 ]'
R=$(add "chat (new issue?): e" $'User: top 12 things\nReceptionist: ok')
say "$R" 12; check "B8 2-digit bare number does not count" '[ $rc -eq 2 ]'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
