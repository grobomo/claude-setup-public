#!/usr/bin/env bash
# shellcheck disable=SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for tools/pick-peer-verify (#4515). Usage: bash tests/test_pick_peer_verify.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CALLS=$T/calls
printf '#!/bin/sh\necho "$*" >> "$CALLS"\n' > "$T/board"; chmod +x "$T/board"
export BOARD_CMD=$T/board
export PEER_VERIFY_CARDS=$T/cards PEER_VERIFY_PRS=$T/prs
cat > "$T/cards" <<J
[{"number":10,"status":"Verify","labels":["p0-of-1728"],"updated":"2026-12-01"},
 {"number":11,"status":"Verify","labels":["p0-of-1728"],"updated":"2026-12-02"},
 {"number":12,"status":"Queued","labels":["p0-of-1728"],"updated":"2026-11-01"},
 {"number":13,"status":"Verify","labels":[],"updated":"2026-10-01"}]
J
cat > "$T/prs" <<J
[{"card":10,"headRefName":"claude2/10-x","number":900},
 {"card":11,"headRefName":"claude3/11-y","number":901}]
J
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
P=$ROOT/tools/pick-peer-verify
out=$($P --worker claude1 2>&1); rc=$?
check "1 oldest Verify p0 card picked, backlog counts 2" '[ $rc -eq 0 ] && [[ "$out" == *"VERIFY-BACKLOG 2"* ]] && [[ "$out" == *"job 10 worker claude1 pr 900"* ]]'
out=$($P --worker claude2 2>&1); rc=$?
check "2 builder is refused, next card picked" '[[ "$out" == *"job 11 "* ]] && [[ "$out" != *"job 10 "* ]]'
cat > "$T/cards" <<J
[{"number":10,"status":"Verify","labels":["p0-of-1728"],"updated":"2026-12-01"}]
J
out=$($P --worker claude2 2>&1); rc=$?
check "3 only own card: none, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"none"* ]] && [[ "$out" != *"job"* ]]'
out=$($P 2>&1); rc=$?
check "4 no worker: exit 2" '[ $rc -eq 2 ]'
: > "$CALLS"; out=$($P --pass 10 --worker claude1 2>&1)
check "5 pass moves card to Done" 'grep -q "^move 10 Done" "$CALLS"'
: > "$CALLS"; out=$($P --fail 10 --worker claude1 --run /tmp/r 2>&1)
check "6 fail files a p0-of-1728 card with the run" 'grep -q "^add Queued .*#10.*/tmp/r.*--label p0-of-1728" "$CALLS"'
# 7-9 (#4637): a builder cannot pass or fail its own card
: > "$CALLS"; out=$($P --pass 10 --worker claude2 2>&1); rc=$?
check "7 builder --pass refused, exit 3, no board call" '[ $rc -eq 3 ] && [ ! -s "$CALLS" ]'
: > "$CALLS"; out=$($P --fail 10 --worker claude2 --run /tmp/r 2>&1); rc=$?
check "8 builder --fail refused, exit 3, no board call" '[ $rc -eq 3 ] && [ ! -s "$CALLS" ]'
out=$($P --count 2>&1); rc=$?
check "9 --count prints the backlog, no worker needed" '[ $rc -eq 0 ] && [ "$out" = "VERIFY-BACKLOG 1" ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
