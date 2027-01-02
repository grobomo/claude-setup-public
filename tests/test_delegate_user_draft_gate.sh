#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5052 (RCA 0243 Why 3): tools/delegate refuses a --priority user or
# P0 draft that has no full spec; plain drafts still pass.
# Run: bash tests/test_delegate_user_draft_gate.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s; mkdir -p "$STATE_DIR"
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
rows() { cat "$STATE_DIR/delegate.jsonl" 2>/dev/null | wc -l; }
Q='please stop the compaction loop first'
echo "{\"at\":\"T1\",\"q\":\"$Q\"}" >"$STATE_DIR/receptionist-chats.jsonl"
FULL='Plan: stop compaction. Step 1: cap it. Files: a.py. Done when: the test passes.'
tools/delegate --draft --priority user "do \"$Q\" now" 2>"$D/e"; rc=$?
t "user draft without spec rc 2 ($rc)" [ "$rc" = 2 ]
t "says write Plan: with Steps and Done when" grep -q 'write Plan: with Steps and Done when' "$D/e"
t "no row" [ "$(rows)" = 0 ]
tools/delegate --draft "(P0; part of #1) speed up the planner now" 2>/dev/null; rc=$?
t "P0 draft without spec rc 2 ($rc)" [ "$rc" = 2 ]
t "still no row" [ "$(rows)" = 0 ]
tools/delegate --draft --priority user "$FULL do \"$Q\"" >/dev/null; rc=$?
t "user draft with full spec rc 0 ($rc)" [ "$rc" = 0 ]
tools/delegate --draft "P0 $FULL" >/dev/null 2>&1; rc=$?
t "P0 text opening before Plan: refused ($rc)" [ "$rc" = 2 ]
tools/delegate --draft "check why P0 cards wait so long" >/dev/null; rc=$?
t "P0 mid-text plain draft rc 0 ($rc)" [ "$rc" = 0 ]
t "2 rows" [ "$(rows)" = 2 ]
exit $fail
