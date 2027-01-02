#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test (dl-da3926be, #4142, part of #1728): a direct Claude Code chat
# recorded by post-direct-chat.py is found by delegate --quote-chat.
# Run: bash tests/test_delegate_direct_chat_quote.sh
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s; mkdir -p "$STATE_DIR"
printf '#!/bin/sh\nexit 0\n' > "$D/stub"; chmod +x "$D/stub"
printf 'print("#7 x")\n' > "$D/st.py"
export SECRETARY_CMD=$D/stub BOARD_CMD=$D/stub STATUS_CMD=$D/st.py
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
printf '{"prompt":"Please build the direct chat quote feature now, not later"}' \
  | python3 -I modules/claude/continuous-work/post-direct-chat.py
f=$STATE_DIR/direct-chats.jsonl
t "row written" test -s "$f"
at=$(python3 -I -c 'import json,sys;print(json.loads(open(sys.argv[1]).readline())["at"])' "$f")
t "at has seconds and zone" grep -qE '^[0-9-]{10} [0-9:]{8} ' <<<"$at"
out=$(tools/delegate --draft --priority user --quote-chat "$at" "Plan: do it. Step 1: write it. Files: a.py. Done when: the test passes. build the quote feature" 2>"$D/err")
t "delegate finds the direct chat" [ $? = 0 ] && t "key printed" grep -qE '^dl-' <<<"$out"
t "quote in row" grep -qF "Please build the direct chat quote feature now" "$STATE_DIR/delegate.jsonl"
tools/delegate --draft --quote-chat "2000-01-01 00:00:00 CST" "x y z" 2>"$D/err"
t "unknown AT exits 2" [ $? = 2 ]
t "error names both files" grep -q 'receptionist-chats.jsonl or direct-chats.jsonl' "$D/err"
exit $fail
