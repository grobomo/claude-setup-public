#!/usr/bin/env bash
# Tests for recall-notes.py (#1415): a fake finder, no network.
# Usage: bash tests/test_recall_notes.sh [hook.py]
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
H=${1:-$HERE/recall-notes.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state REMIND_HEADLESS=0 CLAUDE_STATUS_NAME=tw
export RECALL_CARD_CMD="echo card text"
mkdir -p "$STATE_DIR/status"
echo '{"task":"#9 Fixing the sudo grant"}' > "$STATE_DIR/status/tw.task"
cat > "$T/find" <<'PY'
#!/usr/bin/env python3
import json, os, sys
a = sys.argv[1:]
print(json.dumps([
 {"kind": "lesson", "file": "wiki/lessons/%d-x.md" % i, "title": "T%d" % i, "first": "F" * int(os.environ.get("FLEN", "100")), "score": 9} for i in range(1, 6)] + [
 {"kind": "decision", "file": "wiki/decisions/000%d-d.md" % i, "title": "D%d" % i, "first": "f.", "score": 5} for i in range(1, 4)]))
PY
chmod +x "$T/find"; export RECALL_FIND=$T/find
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
run() { echo "$1" | python3 -I "$H"; }
DO='{"hook_event_name":"PostToolUse","session_id":"s1","tool_name":"Bash","tool_input":{"command":"tools/doing \"#9 x\""}}'
out=$(run "$DO"); rc=$?
check "1 doing: context, PostToolUse, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *additionalContext* && "$out" == *PostToolUse* ]]'
check "2 budget: 3 lessons + 2 decisions" '[ "$(echo "$out" | python3 -c "import json,sys;t=json.load(sys.stdin)[\"hookSpecificOutput\"][\"additionalContext\"];print(t.count(\"- lesson\"),t.count(\"- decision\"),len(t)<=1500)")" = "3 2 True" ]'
out=$(FLEN=600 run "${DO/s1/s7}")
check "2b hard cap: at most 1500 chars, (trimmed) marker" '[ "$(echo "$out" | python3 -c "import json,sys;t=json.load(sys.stdin)[\"hookSpecificOutput\"][\"additionalContext\"];print(len(t)<=1500,t.endswith(\"(trimmed)\"))")" = "True True" ]'
out=$(run "$DO")
check "3 dedup: next pick shows the rest, never the same note" '[[ "$out" == *4-x.md* && "$out" != *1-x.md* ]]'
run "$DO" >/dev/null; out=$(run "$DO")
check "4 all shown: silent" '[ -z "$out" ]'
EV='{"hook_event_name":"PostToolUse","session_id":"s2","tool_name":"Edit","tool_input":{"file_path":"/a/b/foo.sh"}}'
out=$(run "$EV"); o2=$(run "$EV")
check "5 new path: injects once, same path again silent" '[ -n "$out" ] && [ -z "$o2" ]'
check "6 plain Bash (no tool word): silent" '[ -z "$(run "{\"hook_event_name\":\"PostToolUse\",\"session_id\":\"s3\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"}}")" ]'
SS='{"hook_event_name":"SessionStart","session_id":"s1","source":"compact"}'
out=$(run "$SS")
check "7 compact: forgets, re-injects (SessionStart)" '[[ "$out" == *1-x.md* && "$out" == *SessionStart* ]]'
check "8 startup: silent" '[ -z "$(run "{\"hook_event_name\":\"SessionStart\",\"source\":\"startup\"}")" ]'
check "9 hit log: one JSON line per injection with agent" '[ "$(wc -l < "$STATE_DIR/recall/hits.jsonl")" -ge 4 ] && head -1 "$STATE_DIR/recall/hits.jsonl" | python3 -c "import json,sys;d=json.load(sys.stdin);assert d[\"agent\"]==\"tw\" and len(d[\"notes\"])==5"'
out=$(RECALL_OFF=1 run "{\"hook_event_name\":\"PostToolUse\",\"session_id\":\"s9\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"tools/doing x\"}}")
check "10 env off switch: silent" '[ -z "$out" ]'
touch "$STATE_DIR/recall/off"; out=$(run "$DO" | head -c 1); rm "$STATE_DIR/recall/off"
check "11 marker off switch: silent" '[ -z "$out" ]'
out=$(RECALL_FIND=/nonexistent run "{\"hook_event_name\":\"PostToolUse\",\"session_id\":\"s8\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"tools/doing x\"}}"); rc=$?
check "12 finder missing: fail open" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(echo 'not json' | python3 -I "$H"); rc=$?
check "13 bad input: fail open" '[ $rc -eq 0 ] && [ -z "$out" ]'
out=$(REMIND_HEADLESS=1 run "$DO")
check "14 headless: silent" '[ -z "$out" ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
