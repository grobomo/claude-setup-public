#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# The "Claude todo" allowance in test_no_claude_role_in_ui.sh holds for
# the <title> only, not for prompts, buttons or messages (#4594).
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/modules/comms-app" "$T/tests"
cp "$(dirname "$0")/claude-role-allowlist.txt" "$T/tests/"
chk() { printf '%s\n' "$1" > "$T/modules/comms-app/serve-comms-app.py"
  NO_ROLE_DIR=$T bash "$(dirname "$0")/test_no_claude_role_in_ui.sh" >/dev/null; }
rc=0
chk '<title>Claude todo</title>' || { echo "FAIL: title refused"; rc=1; }
for l in '    "Claude todo will answer"' '<button id="x">Claude todo will answer</button>' 'el.textContent="Claude todo will answer"'; do
  chk "$l" && { echo "FAIL: passed: $l"; rc=1; }
done
[ $rc = 0 ] && echo "ok: Claude todo allowed in title only"
exit $rc
