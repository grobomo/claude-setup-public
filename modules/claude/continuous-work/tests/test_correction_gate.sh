#!/bin/bash
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #4370: correction chat opens a case; RCA page closes it; Stop holds.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/st PROJECT_DIR=$T/p RCA_REFS="" BOARD_CMD=/bin/true
mkdir -p "$STATE_DIR" "$PROJECT_DIR/wiki/rca"
printf '#!/bin/sh\necho "#7 x"\n' >"$T/status"; printf '#!/bin/sh\nexit 0\n' >"$T/sec"
export STATUS_CMD=$T/status SECRETARY_CMD=$T/sec
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
chat() { printf '{"prompt":%s}' "$(printf '%s' "$1" | python3 -c 'import json,sys;print(json.dumps(sys.stdin.read()))')" \
  | python3 -I "$D/post-direct-chat.py"; }
chat "please check the board"
chk "no correction opens none" '[ ! -s $STATE_DIR/user-corrections.jsonl ]'
chat "that is wrong, the manager did not do what I asked"
chk "correction opens a case" '[ "$(wc -l <$STATE_DIR/user-corrections.jsonl)" = 1 ]'
W=$(python3 -I -c 'import json,sys;print(json.loads(open(sys.argv[1]).readline())["when"])' "$STATE_DIR/user-corrections.jsonl")
facts() { python3 -I "$D/user-corrections.py" --facts; }
chk "facts show it" 'facts | grep -q "Corrections without RCA: 1"'
# age the row past 60 min
python3 -I -c 'import json,sys;p=sys.argv[1];r=json.loads(open(p).read());r["t"]-=7200;open(p,"w").write(json.dumps(r)+"\n")' "$STATE_DIR/user-corrections.jsonl"
# fake non-headless "claude" parent: a worker runs this test under claude -p
printf '#!/bin/sh\npython3 -I "$1"\n' >"$T/claude"; chmod +x "$T/claude"
stop() { echo '{"session_id":"abcdefgh","last_assistant_message":"WAITING: x"}' | HOME=$T "$T/claude" "$D/keep-working-on-stop.py"; }
export CLAUDE_STATUS_NAME=mgr
chk "stop holds" 'stop | grep -q "USER CORRECTION WITHOUT RCA"'
printf '# RCA\nCorrection: %s\n' "$W" >"$PROJECT_DIR/wiki/rca/0001-a.md"
chk "page without key does not close" 'facts | grep -q "Corrections without RCA: 1"'
printf '# RCA\nCorrection: %s\nPrevents: dl-30a9b459\n' "$W" >"$PROJECT_DIR/wiki/rca/0001-a.md"
chk "page with dl key closes" '[ -z "$(facts)" ]'
chk "stop no longer holds" '! stop | grep -q "USER CORRECTION WITHOUT RCA"'
# #4756: an open delegate row with the exact Correction line covers the case
rm -f "$PROJECT_DIR/wiki/rca/0001-a.md"
chk "case open again without page" 'facts | grep -q "Corrections without RCA: 1"'
printf '{"key":"dl-11111111","t":1,"text":"publish RCA\\nCorrection: %s x"}\n' "$W" >"$STATE_DIR/delegate.jsonl"
chk "inexact Correction line does not cover" 'facts | grep -q "Corrections without RCA: 1"'
printf '{"key":"dl-11111111","t":1,"text":"publish RCA\\nCorrection: %s\\nPrevents: dl-11111111"}\n' "$W" >"$STATE_DIR/delegate.jsonl"
chk "open delegate row covers" '[ -z "$(facts)" ]'
chk "stop not held by it" '! stop | grep -q "USER CORRECTION WITHOUT RCA"'
printf '{"key":"dl-11111111","done":true,"t":2}\n' >>"$STATE_DIR/delegate.jsonl"
chk "done delegate row no longer covers" 'facts | grep -q "Corrections without RCA: 1"'
exit $fail
