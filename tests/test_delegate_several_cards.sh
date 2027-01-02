#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5212: tools/delegate refuses a TEXT that asks for several cards.
# Run: bash tests/test_delegate_several_cards.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
F='Step 1: write it. Files: a.py. Done when: the test passes.'
tools/delegate "Plan: Planner feed reads assignments: file three cards, part 2 first. $F" 2>"$D/e"; rc=$?
t "three cards refused rc 2 ($rc)" [ "$rc" = 2 ]
t "message says one key is one card" grep -q "one key is one card" "$D/e"
t "no row written" [ ! -s "$STATE_DIR/delegate.jsonl" ]
tools/delegate "Plan: Make cards for parts 3 and 4. $F" 2>/dev/null; rc=$?
t "cards for parts refused ($rc)" [ "$rc" = 2 ]
tools/delegate "Plan: Make 3 cards. $F" 2>/dev/null; rc=$?
t "digit form refused ($rc)" [ "$rc" = 2 ]
tools/delegate --several-cards "Plan: Make three cards. $F" >/dev/null; rc=$?
t "--several-cards overrides ($rc)" [ "$rc" = 0 ]
tools/delegate "Plan: Show the card list. $F" >/dev/null; rc=$?
t "one card accepted ($rc)" [ "$rc" = 0 ]
exit $fail
