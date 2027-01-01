#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #4832 (part of #1728): a restart in the middle of a task shows the task and
# the open ask first in SESSION FACTS; a handoff with an empty field is refused.
# Usage: bash modules/claude/continuous-work/tests/test_handoff_fields_first.sh
export SESSION_HEADLESS=0
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T STATE_DIR=$T/state PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' SYSTEMCTL_CMD=true \
  SNAPSHOT_LOG=$T/snap.log PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' GROUP_STATUS_CMD='' \
  BOARD_CARDS_CACHE=$T/cards.json CLAUDE_STATUS_NAME=tester
mkdir -p "$STATE_DIR/status" "$PROJECT_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
hook() { printf '{"trigger":"auto","session_id":"s","transcript_path":"%s"}' "$1" | python3 -I "${PRE:-$HERE/precompact-save-state.py}"; }
facts() { out=$(sh "${FACTS:-$HERE/show-session-facts.sh}" </dev/null 2>&1); }

echo '{"task": "#77 fixing the widget"}' > "$STATE_DIR/status/tester.task"
cat > "$T/t.jsonl" <<'J'
{"type":"user","timestamp":"2026-12-31T22:04:51Z","message":{"content":"please make the widget faster"}}
{"type":"assistant","message":{"content":[{"type":"text","text":"Profiled it; the slow part is in src/widget.py"},{"type":"tool_use","name":"Bash","input":{"command":"python3 -m pytest tests/test_widget.py -x"}}]}}
{"type":"user","message":{"content":[{"type":"tool_result","content":"ok"}]}}
J
hook "$T/t.jsonl"; facts
first=$(printf "%s\n" "$out" | sed -n 3p)
check "1 RESUME block is the first fact" '[ "${first#- RESUME HERE}" != "$first" ]'
check "2 shows task" 'printf "%s" "$out" | grep -q "current task: #77 fixing the widget"'
check "3 shows open ask verbatim with time" 'printf "%s" "$out" | grep -q "open ask: (2026-12-31T22:04:51) please make the widget faster"'
check "4 shows finding and exact next command" 'printf "%s" "$out" | grep -q "next command: python3 -m pytest tests/test_widget.py -x" && printf "%s" "$out" | grep -q "src/widget.py"'

# empty field: nothing written over the good file, refusal logged; a hand-made bad file is not shown
rm -f "$STATE_DIR/handoff-fields.md"; echo '{"task": ""}' > "$STATE_DIR/status/tester.task"
hook "$T/t.jsonl"
check "5 empty task: no handoff file written" '[ ! -e "$STATE_DIR/handoff-fields.md" ]'
check "6 refusal logged" 'grep -q "current task" "$STATE_DIR/handoff-fields.log"'
printf 'written: now\ncurrent task: x\nopen ask: y\nlast finding: \nnext command: z\n' > "$STATE_DIR/handoff-fields.md"
facts
check "7 file with an empty field is not shown" '! printf "%s" "$out" | grep -q "RESUME HERE"'
# #4844: the planned-restart path writes the same file (--fields-only)
echo '{"task": "#77 fixing the widget"}' > "$STATE_DIR/status/tester.task"; rm -f "$STATE_DIR/handoff-fields.md"
out=$(python3 -I "${PRE:-$HERE/precompact-save-state.py}" --fields-only "$T/t.jsonl")
check "8 restart path writes handoff-fields.md" 'grep -q "^next command: python3 -m pytest" "$STATE_DIR/handoff-fields.md"'
echo '{"task": ""}' > "$STATE_DIR/status/tester.task"; rm -f "$STATE_DIR/handoff-fields.md"
out=$(python3 -I "${PRE:-$HERE/precompact-save-state.py}" --fields-only "$T/t.jsonl"); rc=$?
check "9 restart path: empty field refused, logged, exit 0" '[ $rc = 0 ] && [ ! -e "$STATE_DIR/handoff-fields.md" ] && [[ $out == *refused*"current task"* ]]'
check "10 restart-claude-work.sh calls it" 'grep -q "precompact-save-state.py\" --fields-only" "${RESTART:-$HERE/restart-claude-work.sh}"'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
