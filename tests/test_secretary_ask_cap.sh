#!/bin/bash
# #1534: `secretary say` refuses a new ask at SECRETARY_MAX_OPEN_ASKS.
# shellcheck disable=SC2016,SC2034  # eval strings
# Fake gh, no network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "[]"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
export SECRETARY_MAX_OPEN_ASKS=3
S=$ROOT/tools/secretary
ask() { $S say "o/r#$1" "Pick $1? <!-- ask: a$1|b$1 -->" 2>&1; }
for i in 11 12 13; do ask $i >/dev/null; done
out=$($S open-asks); check "A1 open-asks lists 3, oldest first" '[ "$(echo "$out" | wc -l)" = 3 ] && [[ "$(echo "$out" | head -1)" == *o/r#11 ]]'
out=$(ask 14); rc=$?
check "A2 4th new ask refused, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"refused: 3 asks open (cap 3)."* ]]'
out=$(ask 11); rc=$?
check "A3 repeat of an open ask still allowed" '[ $rc -eq 0 ]'
out=$($S say o/r#15 'Steps <!-- ask: ok|problem -->' 2>&1); rc=$?
check "A4 Verify buttons exempt" '[ $rc -eq 0 ]'
out=$($S say o/r#16 'Batch <!-- queue-ask:abc --> <!-- ask: go|stop -->' 2>&1); rc=$?
check "A5 approval-queue batch ask exempt" '[ $rc -eq 0 ]'
echo '{"card": 17}' > "$T/P0"
out=$(ask 17); rc=$?
check "A6 the P0 card is exempt" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#18 'plain note' 2>&1); rc=$?
check "A7 a comment without an ask is not capped" '[ $rc -eq 0 ]'
out=$(SECRETARY_MAX_OPEN_ASKS=50 ask 19); rc=$?
check "A8 the cap is configurable" '[ $rc -eq 0 ]'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
