#!/usr/bin/env bash
# Tests for #4022: tools/doing says "timed out" (not rate limit) when sync-now
# runs past DOING_SYNC_TIMEOUT; rc 75 still says rate limit; the fast path
# "board promote N" runs first; the header names the timer.
# Usage: bash tests/test_doing_sync_timeout.sh
# shellcheck disable=SC2016,SC2034
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=tester
export CLAUDE_AGENT=claude DOING_SYNC_TIMEOUT=1 CALLS=$T/calls
mkdir "$T/bin"
printf '#!/bin/sh\ncase "$*" in *"issue view"*) echo label:manager ;; esac\nexit 0\n' >"$T/bin/gh"; chmod +x "$T/bin/gh"
export PATH=$T/bin:$PATH BOARD_CMD=$T/board
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
fake() { printf '#!/bin/sh\necho "$*" >>"$CALLS"\n[ "$1" = sync-now ] || exit 0\n%s\n' "$1" >"$T/board"
  chmod +x "$T/board"; }
run() { : >"$CALLS"; rm -rf "$STATE_DIR"; out=$("$ROOT/tools/doing" "#7 work" 2>&1); rc=$?; }

fake 'sleep 5'
run
check "1 slow sync-now: timed out message" \
  '[ $rc -eq 0 ] && [[ $out == *"sync timed out after 1 s; the board timer syncs Now later"* ]] && [[ $out != *"rate limit"* ]]'
fake 'exit 75'
run
check "2 rc 75: still rate limit" '[[ $out == *"sync deferred (rate limit)"* ]] && [[ $out != *"timed out"* ]]'
fake 'echo "secondary rate limit" >&2; exit 1'
run
check "3 rate-limit message: rate limit" '[[ $out == *"(rate limit)"* ]]'
fake 'exit 1'
run
check "4 other failure: failed" '[[ $out == *"sync-now failed"* ]]'
fake 'exit 0'
run
check "5 fast path: promote 7 runs before sync-now" \
  '[ "$(grep -n "^promote 7$" "$CALLS" | cut -d: -f1)" -lt "$(grep -n "^sync-now$" "$CALLS" | cut -d: -f1)" ]'
check "6 header names the timer" 'grep -q "wake-idle-claude.sh" "$ROOT/tools/doing"'
# #4599: one admin card per day; a slow ensure never empties the task line.
# Fake board: ensure makes the issue at once, the board item only after 21 s
# (longer than the old 20 s cap); it finds a card only through the items file.
afake() { cat >"$T/board" <<'EOF'
#!/bin/sh
echo "$*" >>"$CALLS"
case $1 in
  ensure) if [ -s "$TD/items" ]; then head -1 "$TD/items"; exit 0; fi
    n=$((900 + $(wc -l <"$TD/issues"))); echo "$n" >>"$TD/issues"
    sleep "${ENSURE_SLEEP:-21}"; echo "$n" >>"$TD/items"; echo "$n" ;;
esac
exit 0
EOF
  chmod +x "$T/board"; }
areset() { : >"$CALLS"; : >"$TD/issues"; : >"$TD/items"; rm -rf "$STATE_DIR"; }
line() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$STATE_DIR/status/tester.task" 2>/dev/null; }
export TD=$T  # not T: tools/doing uses and exports T
afake; areset
out=$("$ROOT/tools/doing" "admin first" 2>&1); out2=$("$ROOT/tools/doing" "" 2>&1)
# the job runs gh (up to 20 s) before ensure: wait until ensure is logged
for _ in $(seq 1 30); do grep -q "^ensure" "$CALLS" && break; sleep 1; done
check "7a slow ensure: two calls start one ensure, line not written" \
  '[ "$(grep -c "^ensure" "$CALLS")" = 1 ] && [ -z "$(line)" ]'
for _ in $(seq 1 40); do [ -s "$STATE_DIR/admin-card-$(date +%F)" ] && break; sleep 1; done
out=$("$ROOT/tools/doing" "" 2>&1)
check "7 slow ensure: one admin card, task line names it" \
  '[ "$(wc -l <"$TD/issues")" = 1 ] && [[ $(line) == "#900 Manager admin "* ]]'
check "7b number kept: third call made no new ensure" '[ "$(grep -c "^ensure" "$CALLS")" = 1 ]'
sleep 1
check "7c admin text went to the card body" 'grep -q "^admin-log 900 first" "$CALLS"'
afake; areset
"$ROOT/tools/doing" "#7 work" >/dev/null 2>&1; : >"$CALLS"
out=$("$ROOT/tools/doing" "admin hello" 2>&1); rc=$?
check "8 admin TEXT, no number yet: old line kept, no card filed" \
  '[ $rc -eq 0 ] && [ "$(line)" = "#7 work" ] && ! grep -q "^ensure admin" "$CALLS"'
sleep 22
# an open issue with the title is adopted, not duplicated
areset
printf '#!/bin/sh\n[ "$1 $2" = "issue list" ] && echo 555\ncase "$*" in *"issue view"*) echo label:manager ;; esac\nexit 0\n' >"$T/bin/gh"
afake
"$ROOT/tools/doing" "" >/dev/null 2>&1; sleep 2
check "9 existing open issue: adopt, no ensure" \
  'grep -q "^adopt 555$" "$CALLS" && ! grep -q "^ensure" "$CALLS" && [ "$(cat "$STATE_DIR/admin-card-$(date +%F)")" = 555 ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
