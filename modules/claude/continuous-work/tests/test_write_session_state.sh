#!/usr/bin/env bash
# Tests for write-session-state.py on a synthetic transcript with every
# record type seen in real transcripts (2026-12-06).
# Usage: bash tests/test_write_session_state.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/write-session-state.py}
T=$(mktemp -d); export HOME=$T
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
P=$T/proj; mkdir -p "$P/sub"; TD=$T/.claude/projects/-${P//[!A-Za-z0-9]/-}; TD=${TD/--/-}
mkdir -p "$TD" "$T/.claude/projects/$(echo "$P/sub" | sed 's/[^A-Za-z0-9]/-/g')"
python3 - "$TD/main.jsonl" <<'PY'
import json, sys
tok = "ghp_" + "a" * 36
R = [
 {"type": "user", "timestamp": "2026-12-06T10:00:00Z", "message": {"content": "please build the parser"}},
 {"type": "assistant", "timestamp": "2026-12-06T10:01:00Z", "message": {"content": [
   {"type": "thinking", "thinking": "SECRET-THOUGHT"},
   {"type": "text", "text": "Plan: port it. Check mark ✓ here."},
   {"type": "tool_use", "id": "t1", "name": "Bash", "input": {"command": "echo hi"}}]}},
 {"type": "user", "timestamp": "2026-12-06T10:01:05Z", "message": {"content": [
   {"type": "tool_result", "tool_use_id": "t1", "content": "hi BODY-OF-TOOL-OUTPUT " + "x" * 500}]}},
 {"type": "assistant", "timestamp": "2026-12-06T10:02:00Z", "message": {"content": [
   {"type": "text", "text": "Second step, token " + tok}]}},
 {"type": "user", "timestamp": "2026-12-06T10:03:00Z", "message": {"content":
   "<system-reminder>hook says KEEP WORKING</system-reminder>"}},
 {"type": "user", "timestamp": "2026-12-06T10:03:30Z", "message": {"content": "Stop hook feedback:\nKEEP WORKING."}},
 {"type": "queue-operation", "operation": "enqueue", "timestamp": "2026-12-06T10:04:00Z", "content": "also do the review timer"},
 {"type": "queue-operation", "operation": "enqueue", "timestamp": "2026-12-06T10:04:10Z", "content": "<task-notification>done</task-notification>"},
 {"type": "user", "timestamp": "2026-12-06T10:05:00Z", "message": {"content": "## Context Usage\n\n| big table |"}},
 {"type": "system", "subtype": "compact_boundary"},
 {"type": "user", "timestamp": "2026-12-06T10:06:00Z", "message": {"content": "last user message"}},
]
with open(sys.argv[1], "w") as f:
    f.write("\n".join(json.dumps(r) for r in R) + "\nnot json at all\n")
PY
echo '{"type":"user","message":{"content":"OLD SUBFOLDER SESSION"}}' > "$T/.claude/projects/$(echo "$P/sub" | sed 's/[^A-Za-z0-9]/-/g')/old.jsonl"
touch -d "1 hour ago" "$T/.claude/projects/$(echo "$P/sub" | sed 's/[^A-Za-z0-9]/-/g')/old.jsonl"
O=$T/state.md
out=$(cd "$P/sub" && python3 -I "$S" --out "$O" 2>&1); rc=$?
st=$(cat "$O" 2>/dev/null)
check "1 runs from a subfolder, picks the newest transcript (not the old subfolder one)" '[ $rc -eq 0 ] && [[ "$st" == *"please build the parser"* ]] && [[ "$st" != *"OLD SUBFOLDER"* ]]'
check "2 user messages section lists user messages in order" '[[ "$st" == *"User'"'"'s last messages"*"please build the parser"*"also do the review timer"*"last user message"*"## Recent activity"* ]]'
check "3 mid-work message kept and labeled" '[[ "$st" == *"(sent while Claude worked) also do the review timer"* ]]'
check "4 noise dropped: hook text, stop feedback, task notice, /context" '[[ "$st" != *"KEEP WORKING"* ]] && [[ "$st" != *"task-notification"* ]] && [[ "$st" != *"Context Usage"* ]]'
check "5 thinking dropped; tool shown as one line with short result" '[[ "$st" != *"SECRET-THOUGHT"* ]] && [[ "$st" == *"[$ echo hi] -> hi BODY-OF-TOOL-OUTPUT"* ]] && [[ "$st" != *"xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"* ]]'
check "6 GitHub token masked" '[[ "$st" == *"[GITHUB-TOKEN]"* ]] && [[ "$st" != *ghp_aaaa* ]]'
check "7 ASCII only" '! LC_ALL=C grep -q "[^ -~]" "$O"'
check "8 compaction marked; consecutive Claude records merged" '[[ "$st" == *"context compacted"* ]] && [ "$(grep -c "^--- Claude" "$O")" = 1 ]'
out=$(cd "$P" && python3 -I "$S" --out "$O" --max-chars 1200 2>&1)
check "9 max-chars cap keeps newest part" '[ "$(wc -c < "$O")" -lt 1600 ] && grep -q "last user message" "$O"'
out=$(cd "$T" && HOME=$T/empty python3 -I "$S" --out "$O" 2>&1); rc=$?
check "10 no transcript: exit 1 with a message" '[ $rc -eq 1 ] && [[ "$out" == *"no transcript"* ]]'

echo "---"; echo "passed $pass, failed $fail"
rm -rf "$T"
[ $fail -eq 0 ]
