#!/usr/bin/env bash
# Tests for post-direct-chat.py (#4000): one outbox comment per real
# user prompt; none for notifications or headless runs.
# Usage: bash tests/test_post_direct_chat.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
M=$ROOT/modules/claude/continuous-work
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state; mkdir -p "$STATE_DIR"
export CALLS=$T/calls
printf '#!/bin/sh\necho "say $*" >> "$CALLS"\nfor a; do [ "$a" = -F ] && f=1; done\nfor a; do last=$a; done\ncat "$last" >> "$CALLS"\n' > "$T/sec"
printf '#!/bin/sh\necho 55\n' > "$T/board"
chmod +x "$T/sec" "$T/board"
export SECRETARY_CMD=$T/sec BOARD_CMD=$T/board
fail=0
ck() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
hook() { : > "$CALLS"; printf '{"session_id":"s","prompt":%s}' "$(python3 -I -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")" \
  | MARK_HEADLESS=${H:-0} sh "$M/mark-board-working.sh"; settle; }
# the poster runs detached: poll up to 3 s for its say line, so a
# positive case returns at once (no fixed sleep); a negative case
# waits the full 3 s for a say that must never come
settle() { i=0; while [ $i -lt 30 ]; do
  grep -q "^say" "$CALLS" && { sleep 0.2; return; }
  sleep 0.1; i=$((i+1)); done; }
# the helper runs "python3 -I STATUS --current": make STATUS a python file
printf 'import os\nprint(open(os.environ["TASKF"]).read())\n' > "$T/st.py"
export STATUS_CMD=$T/st.py
export TASKF=$T/task
echo "#4000 Working" > "$TASKF"
hook "hello manager"
ck "T1 task-line card" 'grep -q "say --no-ask [^ ]*#4000 " "$CALLS" && [ "$(grep -c "^say" "$CALLS")" = 1 ]'
ck "T2 header and quote" 'grep -q "Direct chat to the manager (Claude Code):" "$CALLS" && grep -q "^> hello manager" "$CALLS" && grep -q "CST" "$CALLS"'
: > "$TASKF"
hook "no task"
ck "T3 fallback card" 'grep -q "say --no-ask [^ ]*#55 " "$CALLS"'
hook "<task-notification>done</task-notification>"
ck "T4 notification gives none" '! grep -q "^say" "$CALLS"'
H=1 hook "headless"
ck "T5 headless gives none" '! grep -q "^say" "$CALLS"'
hook "Wake button (automated wake-up): go on"
ck "T6 wake line gives none" '! grep -q "^say" "$CALLS"'
CLAUDE_AGENT=claude3 hook "worker"
ck "T7 worker gives none" '! grep -q "^say" "$CALLS"'
exit $fail
