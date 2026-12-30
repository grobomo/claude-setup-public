#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# test_chat_stop_phases.sh (#4212, part of #1728): the chat Stop x ends
# the turn in every phase: pre-work (before the model starts), the
# model call, a link turn; with nothing running it answers 409.
# Starts its own comms-app on a free port with a fake claude (sleeps
# 60 s) and a fake board (slow while T/slow exists). No network.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
SRV=$H/modules/comms-app/serve-comms-app.py
fail=0
ok() { echo "PASS $1"; }
no() { echo "FAIL $1"; fail=1; }
T=$(mktemp -d)
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/st" "$T/rec"
printf '#!/bin/sh\necho $$ > %s/pid\nsleep 60\n' "$T" > "$T/claude"
printf '#!/bin/sh\n[ -e %s/slow ] || exit 1\ntouch %s/board-started\nsleep 4\nexit 1\n' \
  "$T" "$T" > "$T/board"
printf '#!/bin/sh\necho "$@" >> %s/secretary-calls\n' "$T" > "$T/sec"
cp "$H/modules/comms-app/tests/fake-gh.py" "$T/gh"
chmod 700 "$T/claude" "$T/board" "$T/sec" "$T/gh"
echo "page text" > "$T/page"
PORT=$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
STATE_DIR=$T/st COMMS_REPO=o/r CLAUDE_BIN=$T/claude SCOPE_CMD='' \
  RECEPTION_DIR=$T/rec SECRETARY=$T/sec GH=$T/gh BOARD=$T/board \
  WIKI_MD=$H/wiki BIND=127.0.0.1 PORT=$PORT CLAUDE_STATUS_NAME=claude \
  COMMS_PEOPLE=127.0.0.1=user1 WG_PEOPLE_FILE=$T/no-wg \
  WEB_FETCH_STUB_FILE=$T/page \
  python3 -I "$SRV" > "$T/log" 2>&1 &
PID=$!
B=http://127.0.0.1:$PORT
TOKEN=
for _ in $(seq 60); do
  TOKEN=$(curl -s "$B/chat" | sed -n 's/.*data-token="\([^"]*\)".*/\1/p' | head -1)
  [ -n "$TOKEN" ] && break
  sleep 0.3
done
[ -n "$TOKEN" ] && ok "app is up" || { no "app is up: $(tail -5 "$T/log")"; exit 1; }

wait_for() {  # wait_for SECONDS TEST...: poll a condition
  local n=$(($1 * 10)); shift
  for _ in $(seq "$n"); do "$@" && return 0; sleep 0.1; done
  return 1
}
alive() { [ -s "$T/pid" ] && kill -0 "$(cat "$T/pid")" 2>/dev/null; }
gone() { [ -s "$T/pid" ] && ! kill -0 "$(cat "$T/pid")" 2>/dev/null; }
start() {  # start TEXT OUTFILE: a chat turn in the background
  curl -s -m 90 -H 'Content-Type: application/json' \
    -d "{\"text\":\"$1\",\"sid\":\"\",\"token\":\"$TOKEN\"}" \
    "$B/api/chat" > "$2" &
  CURL=$!
}
stop() {  # prints HTTP code and body of one Stop tap
  curl -s -m 10 -w ' %{http_code}' -H 'Content-Type: application/json' \
    -d "{\"token\":\"$TOKEN\"}" "$B/api/chat/cancel"
}

# 1. pre-work: the board call is slow, no model process exists yet
touch "$T/slow"
start "question one" "$T/o1"
wait_for 10 test -e "$T/board-started" || no "pre-work: board never called"
r=$(stop)
[[ $r == *' 200' ]] && ok "pre-work: Stop answers 200" || no "pre-work: Stop answers 200 (got $r)"
wait "$CURL"
grep -q '"cancelled": true' "$T/o1" && grep -q '"question one"' "$T/o1" \
  && ok "pre-work: the turn ends cancelled, question back" \
  || no "pre-work: turn ends cancelled (got $(cat "$T/o1"))"
[ ! -e "$T/pid" ] && ok "pre-work: the model never started" \
  || no "pre-work: the model started after Stop"
rm -f "$T/slow"

# 2. the model call
start "question two" "$T/o2"
wait_for 10 alive || no "model: fake claude never started"
r=$(stop)
[[ $r == *' 200' ]] && ok "model: Stop answers 200" || no "model: Stop answers 200 (got $r)"
wait_for 5 gone && ok "model: process killed" || no "model: process killed"
wait "$CURL"
grep -q '"cancelled": true' "$T/o2" && ok "model: the turn ends cancelled" \
  || no "model: turn ends cancelled (got $(cat "$T/o2"))"
rm -f "$T/pid"

# 3. a link turn (web_turn)
start "what is https://example.com/x" "$T/o3"
wait_for 10 alive || no "link: fake claude never started"
r=$(stop)
[[ $r == *' 200' ]] && ok "link: Stop answers 200" || no "link: Stop answers 200 (got $r)"
wait_for 5 gone && ok "link: process killed" || no "link: process killed"
wait "$CURL"
grep -q '"cancelled": true' "$T/o3" && ok "link: the turn ends cancelled" \
  || no "link: turn ends cancelled (got $(cat "$T/o3"))"

# 4. nothing running
r=$(stop)
[[ $r == *'nothing running'*' 409' ]] && ok "idle: Stop answers 409 nothing running" \
  || no "idle: Stop answers 409 (got $r)"
[ ! -e "$T/secretary-calls" ] && ok "nothing routed" || no "something was routed"
[ ! -e "$T/st/receptionist-chats.jsonl" ] && ok "no chat logged" || no "a chat was logged"
# the page shows the server's answer (browser check: test_chat_stop_button.py)
grep -q '"stop: "+(d.error||r.status)' "$SRV" && ok "JS shows the Stop answer" \
  || no "JS shows the Stop answer"
[ "$fail" = 0 ] || { echo "server log:"; tail -20 "$T/log"; }
exit "$fail"
