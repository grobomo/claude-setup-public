#!/usr/bin/env bash
# Tests for the token monitor (#4745): replay transcripts.
# Usage: bash tests/test_watch_session_tokens.sh
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
W=$ROOT/modules/claude/continuous-work
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
chk() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
row() { printf '{"type":"system","subtype":"compact_boundary","timestamp":"%s"}\n' "$1"; }
NOW=$(date -u -d 2026-12-31T12:00:00Z +%s)
run() { STATE_DIR=$T/s WST_NOW=$NOW python3 -I "$W/watch-session-tokens.py" "$1"; }
rm -rf "$T/s"
{ row 2026-12-31T11:30:00Z; row 2026-12-31T11:50:00Z; } > "$T/two.jsonl"
run "$T/two.jsonl"
chk "2 in 20 min sets mark" '[ -s "$T/s/restart-wanted" ]'
chk "one log row" '[ "$(wc -l < "$T/s/restart-wanted.log")" = 1 ]'
run "$T/two.jsonl"
chk "no second row" '[ "$(wc -l < "$T/s/restart-wanted.log")" = 1 ]'
rm -rf "$T/s"
{ row 2026-12-31T09:00:00Z; row 2026-12-31T11:50:00Z; } > "$T/old.jsonl"
run "$T/old.jsonl"
chk "old compaction: no mark" '[ ! -e "$T/s/restart-wanted" ]'
printf '{"message":{"usage":{"input_tokens":5,"cache_read_input_tokens":160000}}}\nnot json\n' > "$T/big.jsonl"
run "$T/big.jsonl"
chk "big context sets mark" 'grep -q '"'"'context 160005'"'"' "$T/s/restart-wanted"'
rm -rf "$T/s"
run "$T/missing.jsonl"
chk "missing file: no crash, no mark" '[ ! -e "$T/s/restart-wanted" ]'
echo '{"trigger":"auto","session_id":"x"}' | STATE_DIR=$T/s python3 -I "$W/precompact-save-state.py"
chk "PreCompact saves note and mark" 'grep -q '"'"'trigger: auto'"'"' "$T/s/precompact-state.md" && [ -s "$T/s/restart-wanted" ]'
chk "PreCompact survives bad input" 'echo '"'"'garbage'"'"' | STATE_DIR=$T/s2 python3 -I "$W/precompact-save-state.py"'
mkdir -p "$T/f"; echo 3 > "$T/f/compactions"; echo $(( $(date +%s) - 3600 )) > "$T/f/session-start"
out=$(STATE_DIR=$T/f CLAUDE_WORK_SESSION=1 BOARD_CMD='' PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' GROUP_STATUS_CMD='' AFTER_DEPLOY_CMD='' SECRETARY_CMD='' P0_SUPPORT_CMD='' PLANNER_FACTS='' BOARD_TOOL='' HOME=$T/h sh "$W/show-session-facts.sh" < /dev/null 2>/dev/null)
chk "facts line" 'echo "$out" | grep -q '"'"'Compactions per session-hour: 3.0'"'"''
chk "wake tick calls the monitor (#4766)" 'grep -q "python3 -I \"\$WST\"" "$W/wake-idle-claude.sh"'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
