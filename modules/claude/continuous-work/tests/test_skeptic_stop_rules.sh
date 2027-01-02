#!/bin/bash
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #4715 (dl-39e590a9): agreement needs a check; research needs Checked:/Dissent:.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/st PROJECT_DIR=$T/p BOARD_CMD=/bin/true CLAUDE_STATUS_NAME=mgr
mkdir -p "$STATE_DIR" "$PROJECT_DIR"
printf '#!/bin/sh\necho "#7 x"\n' >"$T/status"; printf '#!/bin/sh\nexit 0\n' >"$T/sec"
export STATUS_CMD=$T/status SECRETARY_CMD=$T/sec
printf '#!/bin/sh\npython3 -I "$1"\n' >"$T/claude"; chmod +x "$T/claude"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
# tr USER_TEXT [TOOL CMD]: write a transcript
tr() { python3 -I - "$@" >"$T/t.jsonl" <<'PY'
import json, sys
print(json.dumps({"type": "user", "message": {"content": sys.argv[1]}}))
if len(sys.argv) > 2:
    print(json.dumps({"type": "assistant", "message": {"content": [{"type": "tool_use",
        "name": sys.argv[2], "input": {"command": sys.argv[3]}}]}}))
PY
}
# stop MSG [extra json]: run the real hook
stop() { python3 -I -c 'import json,sys;print(json.dumps({"session_id":"abcdefgh","transcript_path":sys.argv[1],"last_assistant_message":sys.argv[2]}))' "$T/t.jsonl" "$1" \
  | HOME=$T "$T/claude" "$D/keep-working-on-stop.py"; }
C="the queue file is always sorted by time"
tr "$C"
chk "agree, no tool: blocked" 'stop "You are right, it is sorted.
WAITING: x" | grep -q "AGREEMENT WITHOUT A CHECK"'
chk "good catch, no tool: blocked" 'stop "Good catch.
WAITING: x" | grep -q "AGREEMENT WITHOUT"'
chk "agree but says unchecked: pass" '! stop "Agreed, but I have not checked it.
WAITING: x" | grep -q "AGREEMENT"'
tr "$C" Bash "sort -c queue.txt"
chk "agree after a check: pass" '! stop "You are right, it is sorted.
WAITING: x" | grep -q "AGREEMENT"'
tr "is the queue file sorted by time?"
chk "a question is not a claim: pass" '! stop "Yes, it is.
WAITING: x" | grep -q "AGREEMENT"'
tr "$C"
chk "disagree without tool: pass" '! stop "No, it is not, see the log.
WAITING: x" | grep -q "AGREEMENT"'
chk "second stop (hook active) passes" '! echo "{\"stop_hook_active\":true,\"transcript_path\":\"$T/t.jsonl\",\"last_assistant_message\":\"Agreed.\\nWAITING: x\"}" | HOME=$T "$T/claude" "$D/keep-working-on-stop.py" | grep -q AGREEMENT'
tr "$C" Bash "tools/delegate card the user said the queue is sorted"
chk "user said into a delegate, no check: blocked" 'stop "Sent.
WAITING: x" | grep -q "UNCHECKED CLAIM DELEGATED\|SKEPTIC CHECK (#4709)"'
# shellcheck disable=SC2034
R="Reddit (community opinion) favors tool A. I recommend tool A."
tr "go research it"
chk "research, no Checked/Dissent: blocked" 'stop "$R
WAITING: x" | grep -q "RESEARCH WITHOUT CHECKED"'
chk "only Checked: still blocked" 'stop "$R
Checked: docs confirm it.
WAITING: x" | grep -q "a Dissent: line"'
chk "both lines: pass" '! stop "$R
Checked: docs confirm it.
Dissent: r/x says B is faster; not taken, slower here.
WAITING: x" | grep -q "RESEARCH WITHOUT"'
# shellcheck disable=SC2034
RF=$D/../research/tests/fixtures
chk "#5051 passing research file: pass" '! stop "$R
Research file: $RF/good.md
WAITING: x" | grep -q "RESEARCH WITHOUT"'
chk "#5051 failing research file (3 threads): blocked" 'stop "$R
Research file: $RF/three-threads.md
WAITING: x" | grep -q "RESEARCH WITHOUT"'
chk "no recommendation: pass" '! stop "Reddit says A.
WAITING: x" | grep -q "RESEARCH WITHOUT"'
chk "hook log shows a blocked turn" 'grep -q "block: skeptic" "$T/.cache/claude-setup/work-hooks.log"'
[ $fail = 0 ] && echo "all ok"; exit $fail
