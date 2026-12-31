#!/bin/bash
# #4589: open-direct-chat-card.py makes one manager card per new chat.
# Usage: bash tests/test_open_direct_chat_card.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
H=$ROOT/modules/claude/continuous-work/open-direct-chat-card.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/st CLAUDE_AGENT=claude
mkdir -p "$STATE_DIR"
printf '#!/bin/sh\necho "$*" >> %s/board.calls\n[ -f %s/down ] && exit 1\necho "Now: #$(( 100 + $(wc -l < %s/board.calls) )) x"\n' "$T" "$T" "$T" > "$T/board"
printf '#!/bin/sh\necho "$1" > %s/line\n' "$T" > "$T/doing"
printf 'import os\np="%s/line"\nprint(open(p).read().strip() if os.path.exists(p) else "")\n' "$T" > "$T/status"
chmod +x "$T/board" "$T/doing"
export BOARD_CMD=$T/board DOING_CMD=$T/doing STATUS_CMD=$T/status
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1 (out: ${out:-})"; fail=1; fi; }
chat() { out=$(printf '{"prompt":%s}' "$(printf '%s' "$1" | python3 -c 'import json,sys;print(json.dumps(sys.stdin.read()))')" | python3 -I "$H"); }
cards() { grep -c . "$T/board.calls" 2>/dev/null || echo 0; }

chat "please look at the disk alerts on the server"
chk "new topic: one card, manager flag" '[ "$(cards)" = 1 ] && grep -q -- "--manager" "$T/board.calls" && [[ "$out" == *"#101"* ]]'
chk "task line set to the card" 'grep -q "^#101 Direct chat: please look" "$T/line"'
chat "and also the memory graph"
chk "follow-up within 30 min: no card" '[ "$(cards)" = 1 ] && [[ "$out" == *"follows up"*"#101"* ]]'
chat "please look at the disk alerts on the server"
chk "same text twice: still one card" '[ "$(cards)" = 1 ] && [[ "$out" == *"already"* ]]'
chat "you did not do what I asked, that is wrong"
chk "correction: its own card" '[ "$(cards)" = 2 ] && grep -q "^#102 " "$T/line"'
chat "<task-notification>x</task-notification>"
chk "automated prompt: nothing" '[ "$(cards)" = 2 ] && [ -z "$out" ]'
CLAUDE_AGENT=claude3 chat "worker chat"
chk "worker: nothing" '[ "$(cards)" = 2 ] && [ -z "$out" ]'
# age the window: a chat 31 min later is a new topic
age() { python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["cards"]={k:v-1900 for k,v in d["cards"].items()};json.dump(d,open(p,"w"))' "$STATE_DIR/direct-chat-cards.json"; }
age
chat "a new topic about the router"
chk "after 30 min: new card" '[ "$(cards)" = 3 ]'
age
touch "$T/down"
cp "$STATE_DIR/direct-chat-cards.json" "$T/before.json"
chat "something while the board is down"
chk "board down: says so, no state" '[[ "$out" == *"NO manager card"* ]] && cmp -s "$T/before.json" "$STATE_DIR/direct-chat-cards.json"'
[ $fail = 0 ] && echo "ALL OK"
exit $fail
