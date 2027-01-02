#!/usr/bin/env bash
# Tests for recall-notes.py (#1415). Usage: bash tests/test_recall_notes.sh
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
H=${1:-$HERE/recall-notes.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=tester BOARD_SNAPSHOT=$T/snap
unset RECALL_OFF
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# fake search: logs its argv, prints $T/hits.json (a list of notes)
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/find.log"\n[ -f "%s/fail" ] && exit 1\ncat "%s/hits.json"\n' "$T" "$T" "$T" > "$T/find"; chmod +x "$T/find"
export RECALL_FIND=$T/find
cat > "$T/hits.json" <<'J'
[{"kind":"lesson","file":"wiki/lessons/1-a.md","title":"first lesson (#1)","first":"One.","score":20},
 {"kind":"decision","file":"wiki/decisions/0001-b.md","title":"0001: a decision","first":"Two.","score":15},
 {"kind":"lesson","file":"wiki/lessons/2-c.md","title":"weak lesson (#2)","first":"Three.","score":5}]
J
printf '#7 [Now] Fix the frobnicator\n' > "$T/snap"
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"description":"Reading the wibble code","command":"SECRETCMD"}}]}}' > "$T/tr.jsonl"
doing() { printf '{"hook_event_name":"PostToolUse","session_id":"s1","tool_name":"Bash","tool_input":{"command":"tools/doing \\"#7 Fixing it\\""},"transcript_path":"%s"}' "$T/tr.jsonl" | python3 -I "$H"; }
edit() { printf '{"hook_event_name":"PostToolUse","session_id":"%s","tool_name":"Edit","tool_input":{"file_path":"tools/board"}}' "${1:-s1}" | python3 -I "$H"; }

out=$(doing); rc=$?
check "1 tools/doing: context from PostToolUse, exit 0" '[ $rc -eq 0 ] && [[ "$out" == *additionalContext* && "$out" == *PostToolUse* && "$out" == *"first lesson"* && "$out" == *"0001-b.md"* ]]'
check "2 query = card title + transcript step + phrase; no raw command" 'grep -q "Fix the frobnicator" "$T/find.log" && grep -q "Reading the wibble" "$T/find.log" && grep -q "Fixing it" "$T/find.log" && ! grep -q SECRETCMD "$T/find.log"'
out=$(doing)
check "3 same session again: notes not repeated (dedup)" '[ -z "$out" ]'
check "4 hit log has time, agent, notes" 'python3 -c "import json,sys; r=json.loads(open(sys.argv[1]).readline()); sys.exit(not (r[\"agent\"]==\"tester\" and r[\"notes\"][0].endswith(\"1-a.md\") and r[\"time\"]))" "$STATE_DIR/recall/hits.jsonl"'
out=$(printf '{"hook_event_name":"PostToolUse","session_id":"s2","tool_name":"Bash","tool_input":{"command":"tools/doing \\"#7 Fixing it\\""}}' | python3 -I "$H")
check "5 other session: shown again; no transcript is fine" '[[ "$out" == *"first lesson"* ]]'
out=$(edit s3)
check "6 Edit: only notes at/above the score floor (12)" '[[ "$out" == *"first lesson"* && "$out" == *"a decision"* && "$out" != *"weak lesson"* ]]'
check "7 Edit passes the path to the search" 'tail -1 "$T/find.log" | grep -q -- "--paths tools/board"'
out=$(printf '{"hook_event_name":"PostToolUse","session_id":"s4","tool_name":"Read","tool_input":{}}' | python3 -I "$H")
check "8 other tool: silent" '[ -z "$out" ]'
out=$(printf '{"hook_event_name":"PreToolUse","session_id":"s4","tool_name":"Edit","tool_input":{"file_path":"x"}}' | python3 -I "$H")
check "9 PreToolUse event: silent (PostToolUse is the chosen event)" '[ -z "$out" ]'
out=$(RECALL_OFF=1 edit s5)
check "10 env off switch: silent" '[ -z "$out" ]'
touch "$STATE_DIR/recall/off"; out=$(edit s5)
check "11 marker file off switch: silent" '[ -z "$out" ]'
rm "$STATE_DIR/recall/off"
touch "$T/fail"; out=$(edit s6); rc=$?
check "12 search fails: fail open, silent, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
rm "$T/fail"
out=$(printf 'not json' | python3 -I "$H"); rc=$?
check "13 bad input: silent, exit 0" '[ $rc -eq 0 ] && [ -z "$out" ]'
python3 - "$T/hits.json" <<'PY'
import json, sys
json.dump([{"kind": "lesson", "file": "wiki/lessons/%d-x.md" % i, "title": "t" * 300,
            "first": "f", "score": 30} for i in range(5)], open(sys.argv[1], "w"))
PY
out=$(edit s7)
check "14 hard cap: text trimmed with (trimmed)" 'python3 -c "import json,sys; t=json.loads(sys.argv[1])[\"hookSpecificOutput\"][\"additionalContext\"]; sys.exit(not (len(t)<=1400 and t.endswith(\"(trimmed)\")))" "$out"'
# compact: forget seen, recall for the current task line
cat > "$T/hits.json" <<'J'
[{"kind":"lesson","file":"wiki/lessons/1-a.md","title":"first lesson (#1)","first":"One.","score":20}]
J
mkdir -p "$STATE_DIR/status"; echo '{"time":1,"task":"#7 Fixing it"}' > "$STATE_DIR/status/tester.task"
out=$(edit s8); out=$(edit s8)
check "15 setup: seen once, second silent" '[ -z "$out" ]'
comp() { printf '{"hook_event_name":"SessionStart","source":"%s","session_id":"s8"}' "$1" | python3 -I "$H"; }
out=$(comp startup)
check "16 SessionStart startup: silent" '[ -z "$out" ]'
out=$(comp compact)
check "17 SessionStart compact: re-recalled for the task" '[[ "$out" == *SessionStart* && "$out" == *"first lesson"* ]] && tail -1 "$T/find.log" | grep -q "Fix the frobnicator"'
# slow (cold index): no stall, one detached warm-up, STATE passed on
printf '#!/bin/sh\nprintf "%%s %%s\\n" "$1" "$CLAUDE_SETUP_STATE" >> "%s/warm.log"\n[ "$1" = "index warm-up" ] || sleep 3\n' "$T" > "$T/find"
rm -f "$STATE_DIR/recall/warming" "$T/warm.log"
out=$(RECALL_SEARCH_S=0.3 edit s9); out2=$(RECALL_SEARCH_S=0.3 edit s10); sleep 0.5
check "18 slow search: silent, one detached warm-up per 2 min, same STATE" '[ -z "$out$out2" ] && [ "$(grep -c "^index warm-up" "$T/warm.log")" = 1 ] && grep -q "index warm-up $STATE_DIR" "$T/warm.log"'
# #4987: at most 1 per-call injection per RECALL_EVERY (5) calls; tools/doing not limited
printf '#!/bin/sh\nn=$(cat "%s/ctr" 2>/dev/null || echo 0); n=$((n+1)); echo $n > "%s/ctr"\nprintf "[{\\"kind\\":\\"lesson\\",\\"file\\":\\"wiki/lessons/9%%s-n.md\\",\\"title\\":\\"new %%s\\",\\"first\\":\\"x\\",\\"score\\":30}]" $n $n\n' "$T" "$T" > "$T/find"
r=""; for i in 1 2 3 4 5 6; do o=$(edit g1); [ -n "$o" ] && r="$r$i"; done
check "19 new notes every call: injected on calls 1 and 6 only" '[ "$r" = 16 ]'
out=$(printf '{"hook_event_name":"PostToolUse","session_id":"g1","tool_name":"Bash","tool_input":{"command":"tools/doing \\"#7 Next\\""}}' | python3 -I "$H")
check "20 tools/doing right after an injection: not limited" '[[ "$out" == *additionalContext* ]]'
r=""; for i in 1 2; do o=$(RECALL_EVERY=1 edit g2); [ -n "$o" ] && r="$r$i"; done
check "21 RECALL_EVERY=1: every call may inject" '[ "$r" = 12 ]'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
