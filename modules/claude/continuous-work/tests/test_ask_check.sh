#!/bin/bash
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #4783: ask gate in the manager Stop hook: block questions to the user
# unless they name a goal or a login; quoted questions pass; jsonl log.
set -u
export SESSION_HEADLESS=0 MARK_HEADLESS=0 DIRECT_CHAT=0
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T STATE_DIR=$T/st BOARD_CMD=/bin/true SECRETARY_CMD=/bin/true PACE_CMD=/bin/true
mkdir -p "$STATE_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
ak() { python3 -I -c 'import json,sys; print(json.dumps({"session_id":"ak123456","last_assistant_message":sys.argv[1]}))' "$1" | python3 -I "$D/ask-check.py"; }
blocked() { out=$(ak "$2"); check "$1" '[[ "$out" == *"ASK GATE"* ]]'; }
passes() { out=$(ak "$2"); check "$1" '[ -z "$out" ]'; }
blocked "1 Should I (the 13:26 case)" "Review half done. Should I drop the rest of the review and file the two delegates now?"
blocked "2 Do you want" "Fixed the test. Do you want me to merge it?"
blocked "3 numbered open questions" $'Done.\n\nOpen questions:\n1. Keep the old timer.\n2. Drop the flag.'
blocked "4 a question ending in you" "Which port works for you?"
passes "5 auth ask allowed" "The gh token expired. Can you log in again with gh auth login?"
passes "6 goal ask allowed" "Is scaling workers still your top goal for this week?"
passes "7 quoted question in a report" 'At 13:26 the manager asked "Should I drop the rest of the review?" and was corrected.'
passes "8 blockquote question" $'Report:\n> Do you want me to merge it?\nRCA filed.'
passes "9 code block question" $'```\necho "Should I?"\n```\nDone.'
passes "10 rhetorical, not to the user" "Why did it break? The lock was stale. Fixed."
passes "11 plain report" "Merged PR 12. Next: card 40."
passes "11b not a heading" $'Questions answered: all.\n1. Kept the old timer.\n2. Dropped the flag.'
blocked "11c markdown heading" $'## Questions\n1. Keep the old timer.'
out=$(printf 'not json' | python3 -I "$D/ask-check.py"); rc=$?
check "12 bad input fails open" '[ $rc -eq 0 ] && [ -z "$out" ]'
check "13 jsonl has one line per block (5)" '[ "$(wc -l < "$STATE_DIR/ask-gate-blocks.jsonl")" -eq 5 ]'
check "14 jsonl line names the question" 'grep -q "Should I drop the rest" "$STATE_DIR/ask-gate-blocks.jsonl"'
# through the real hook
printf '#!/bin/bash\npython3 -I "%s"\n' "$D/keep-working-on-stop.py" > "$T/claude"; chmod +x "$T/claude"
printf '{"type":"user","message":{"content":"hi there"}}\n' > "$T/tr"
pl=$(python3 -I -c 'import json,sys; print(json.dumps({"session_id":"ak123456","stop_hook_active":False,"transcript_path":sys.argv[1],"last_assistant_message":"Should I file the delegates now?"}))' "$T/tr")
out=$(printf '%s' "$pl" | "$T/claude" "Fresh session")
check "15 hook blocks with the ask reason" '[[ "$out" == *"\"decision\": \"block\""* && "$out" == *"ASK GATE"* ]]'
check "16 hook log names it" 'grep -q "ak123456 block: ask gate" "$HOME/.cache/claude-setup/work-hooks.log"'
out=$(printf '' | STATE_DIR=$STATE_DIR bash "$D/show-session-facts.sh" 2>/dev/null)
check "17 session facts show the 24 h count" '[[ "$out" == *"Ask gate blocks (24 h): 6"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
