#!/bin/bash
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #4709: skeptic check in the manager Stop hook: agreement without a check,
# "the user said X" into a delegate, research without Checked:/Dissent:.
set -u
export SESSION_HEADLESS=0 MARK_HEADLESS=0 DIRECT_CHAT=0
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME=$T STATE_DIR=$T/st BOARD_CMD=/bin/true SECRETARY_CMD=/bin/true PACE_CMD=/bin/true
mkdir -p "$STATE_DIR"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# mk FILE CHAT [TOOL:COMMAND ...]: a transcript with one user chat, then tool calls
mk() {
  python3 -I - "$@" <<'PY'
import json, sys
f, chat, calls = sys.argv[1], sys.argv[2], sys.argv[3:]
ev = [{"type": "user", "message": {"content": "old chat from earlier"}},
      {"type": "user", "message": {"content": chat}}]
for c in calls:
    name, _, cmd = c.partition(":")
    ev.append({"type": "assistant", "message": {"content": [
        {"type": "tool_use", "name": name, "input": {"command": cmd}}]}})
    ev.append({"type": "user", "message": {"content": [{"type": "tool_result", "content": "ok"}]}})
open(f, "w").write("\n".join(json.dumps(e) for e in ev) + "\n")
PY
}
sk() { python3 -I - "$1" "$2" <<'PY' | python3 -I "$D/skeptic-check.py"
import json, sys
print(json.dumps({"transcript_path": sys.argv[1], "last_assistant_message": sys.argv[2]}))
PY
}
CLAIM="The deploy script is broken because it does not restart the router after a merge."

mk "$T/a" "$CLAIM"
out=$(sk "$T/a" "You're right, the script is broken. I will fix it.")
check "1 agreement words, no tool call: blocked" '[[ "$out" == *"SKEPTIC CHECK"* && "$out" == *"unchecked"* ]]'
for w in "Good catch, it is." "Agreed." "Correct, it fails." "Yes, that is what happens."; do
  out=$(sk "$T/a" "$w"); check "1b '$w' blocked" '[[ "$out" == *"SKEPTIC CHECK"* ]]'
done
mk "$T/b" "$CLAIM" "Bash:grep -n restart tools/deploy-main"
out=$(sk "$T/b" "You're right, the script is broken. I will fix it.")
check "2 same reply after a Bash check: passes" '[ -z "$out" ]'
mk "$T/b2" "$CLAIM" "Read:"
out=$(sk "$T/b2" "Correct, it does not restart.")
check "2b a Read counts as a check" '[ -z "$out" ]'
out=$(sk "$T/a" "You're right that it sounds plausible, but I have not checked it yet (unchecked).")
check "3 says plainly it is unchecked: passes" '[ -z "$out" ]'
out=$(sk "$T/a" "Looking at the script now.")
check "4 no agreement words: passes" '[ -z "$out" ]'
mk "$T/c" "Can you check whether the deploy script restarts the router?"
out=$(sk "$T/c" "Yes, I will look.")
check "5 a question, not a claim: passes" '[ -z "$out" ]'
mk "$T/d" "$CLAIM" "Edit:"
out=$(sk "$T/d" "You're right, fixed.")
check "6 an Edit is not a check: blocked" '[[ "$out" == *"SKEPTIC CHECK"* ]]'
mk "$T/e" "$CLAIM" "Bash:tools/delegate \"fix: the user said the deploy never restarts\""
out=$(sk "$T/e" "Delegated.")
check "7 delegate repeats the user said, no check: blocked" '[[ "$out" == *"delegate command repeats"* ]]'
mk "$T/f" "$CLAIM" "Bash:grep restart tools/deploy-main" "Bash:tools/delegate \"fix: the user said the deploy never restarts\""
out=$(sk "$T/f" "Delegated.")
check "8 delegate after a check: passes" '[ -z "$out" ]'
# the hook's own stop-hook feedback is not a chat: the chat stays the older one
python3 -I - "$T/g" <<'PY'
import json, sys
c = "The deploy script is broken because it does not restart the router after a merge."
ev = [{"type": "user", "message": {"content": c}},
      {"type": "assistant", "message": {"content": [{"type": "tool_use", "name": "Bash", "input": {"command": "ls"}}]}},
      {"type": "user", "message": {"content": "Stop hook feedback: SKEPTIC CHECK ..."}}]
open(sys.argv[1], "w").write("\n".join(json.dumps(e) for e in ev) + "\n")
PY
out=$(sk "$T/g" "You're right, I checked it.")
check "9 check before a hook feedback line still counts" '[ -z "$out" ]'

# research gate
mk "$T/r" "Please look into how other teams handle flaky tests" "WebSearch:"
REC=$'I recommend retrying only known-flaky tests.\nSource: a forum thread.'
out=$(sk "$T/r" "$REC")
check "10 web research + recommendation, no Checked/Dissent: blocked" '[[ "$out" == *"lacks Checked: and Dissent:"* ]]'
out=$(sk "$T/r" "$REC"$'\nChecked: ran the suite here, 3 reruns pass.')
check "11 only Checked: given: blocked for Dissent:" '[[ "$out" == *"lacks Dissent:"* ]]'
out=$(sk "$T/r" "$REC"$'\nChecked: ran the suite here.\nDissent: retries hide real bugs; taken, so only on a list.')
check "12 both lines: passes" '[ -z "$out" ]'
mk "$T/r2" "Please look into how other teams handle flaky tests" "Bash:modules/agent-firewall/summarize-reddit-quarantined r/devops x"
out=$(sk "$T/r2" "$REC")
check "13 Reddit run counts as web research: blocked" '[[ "$out" == *"SKEPTIC CHECK"* ]]'
mk "$T/r3" "Please look into how other teams handle flaky tests" "Bash:ls"
out=$(sk "$T/r3" "$REC")
check "14 no web research: the gate does not fire" '[ -z "$out" ]'
out=$(printf 'not json' | python3 -I "$D/skeptic-check.py"); rc=$?
check "15 bad input: fails open" '[ $rc -eq 0 ] && [ -z "$out" ]'

# through the real hook, with the log line
printf '#!/bin/bash\npython3 -I "%s"\n' "$D/keep-working-on-stop.py" > "$T/claude"; chmod +x "$T/claude"
pl=$(python3 -I -c 'import json,sys; print(json.dumps({"session_id":"sk123456","stop_hook_active":False,"transcript_path":sys.argv[1],"last_assistant_message":"You are right, it is broken."}))' "$T/a")
out=$(printf '%s' "$pl" | "$T/claude" "Fresh session")
check "16 hook blocks with the skeptic reason" '[[ "$out" == *"\"decision\": \"block\""* && "$out" == *"SKEPTIC CHECK"* ]]'
check "17 hook log names it" 'grep -q "sk123456 block: skeptic check" "$HOME/.cache/claude-setup/work-hooks.log"'
pl=$(python3 -I -c 'import json,sys; print(json.dumps({"session_id":"sk123456","stop_hook_active":False,"transcript_path":sys.argv[1],"last_assistant_message":"You are right, it is broken."}))' "$T/b")
out=$(printf '%s' "$pl" | "$T/claude" "Fresh session")
check "18 hook: with a check the skeptic reason is gone" '[[ "$out" != *"SKEPTIC CHECK"* ]]'

echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
