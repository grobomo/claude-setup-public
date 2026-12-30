#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #2085: daily cap on new asks (ASK_DAY_MAX); the rest wait for one digest.
# shellcheck disable=SC2016,SC2034  # eval strings
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "[]"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
export ASK_DAY_MAX=3 SECRETARY_MAX_OPEN_ASKS=50 SECRETARY_DIGEST_TARGET=o/r#900
S=$ROOT/tools/secretary
ask() { $S say "o/r#$1" "Pick $1? <!-- ask: a$1|b$1 -->" 2>&1; }
for i in 11 12 13; do ask $i >/dev/null; done
out=$(ask 14); rc=$?
check "D1 4th new ask: exit 4, queued for digest" '[ $rc -eq 4 ] && [[ "$out" == *"queued for digest"* ]]'
check "D2 one line in ask-digest.jsonl" '[ "$(wc -l < "$T/ask-digest.jsonl")" = 1 ] && grep -q "\"issue\": 14" "$T/ask-digest.jsonl"'
out=$(ask 11); rc=$?
check "D3 repeat of an open ask still posts" '[ $rc -eq 0 ]'
out=$($S say o/r#15 'Run it? gsu step <!-- ask: go|stop -->' 2>&1); rc=$?
check "D4 approval ask (gsu) exempt" '[ $rc -eq 0 ]'
out=$($S say o/r#16 'Steps <!-- ask: ok|problem -->' 2>&1); rc=$?
check "D5 Verify buttons exempt" '[ $rc -eq 0 ]'
out=$($S say o/r#17 'Batch <!-- queue-ask:abc --> <!-- ask: go|stop -->' 2>&1); rc=$?
check "D6 queue ask exempt" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#18 'plain note' 2>&1); rc=$?
check "D7 a note without an ask is not capped" '[ $rc -eq 0 ]'
echo '{"card": 19}' > "$T/P0"
out=$(ask 19); rc=$?
check "D8 the P0 card is exempt" '[ $rc -eq 0 ]'
rm "$T/P0"
out=$(ASK_DAY_MAX=50 ask 20); rc=$?
check "D9 the cap is configurable" '[ $rc -eq 0 ]'
ask 21 >/dev/null
ask 22 >/dev/null
check "D10 two more held" '[ "$(wc -l < "$T/ask-digest.jsonl")" = 3 ]'
$S digest >/dev/null
out=$(python3 -I - "$T/s.db" <<'P'
import sqlite3, sys
print(sqlite3.connect(sys.argv[1]).execute(
    "SELECT issue, body FROM outbox WHERE issue=900").fetchall())
P
)
check "D11 digest posts one comment listing the 3 held asks" '[ "$(echo "$out" | grep -o "Pick 2[12]\|Pick 14" | wc -l)" = 3 ] && [[ "$out" == *"3 question"* ]]'
check "D12 digest empties the queue" '[ ! -e "$T/ask-digest.jsonl" ] && [ ! -e "$T/ask-digest.jsonl.posting" ]'
out=$($S digest 2>&1); rc=$?; [ "$rc" = 0 ] || echo "digest rc $rc"
check "D13 empty queue: digest posts nothing" '[ $rc -eq 0 ] && [ -z "$out" ]'
# callers: board and approval-queue treat 4 as queued, not a failure
check "D14 board secretary_say handles rc 4" 'grep -q "returncode == 4" "$ROOT/tools/board"'
check "D15 approval-queue handles rc 4" 'grep -q "returncode == 4" "$ROOT/tools/approval-queue"'
check "D16 clock job runs secretary digest daily" '[ -x "$ROOT/modules/clock/user-jobs.d/secretary-digest" ] && grep -q "tools/secretary\" digest" "$ROOT/modules/clock/user-jobs.d/secretary-digest" && grep -q "09:00" "$ROOT/modules/clock/user-jobs.d/secretary-digest.json"'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
