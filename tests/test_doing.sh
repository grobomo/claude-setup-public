#!/usr/bin/env bash
# Tests for tools/doing (#487): options never make a card.
# Usage: bash tests/test_doing.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=tester
export CALLS=$T/calls
printf '#!/bin/sh\necho "$*" >> "$CALLS"\n[ "$1" = ensure ] && echo 77\nexit 0\n' > "$T/board"
chmod +x "$T/board"
export BOARD_CMD=$T/board
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { : > "$CALLS"; rm -rf "$STATE_DIR"; out=$("$ROOT/tools/doing" "$@" 2>&1); rc=$?; }
nocall() { [ ! -s "$CALLS" ] && [ ! -e "$STATE_DIR" ]; }

run --help
check "1 --help exits 0 with usage, no side effects" '[ $rc -eq 0 ] && [[ "$out" == *"tools/doing \"#138"* ]] && [[ "$out" != *case* ]] && nocall'
run -h
check "2 -h same" '[ $rc -eq 0 ] && [[ "$out" == *"Set my task line"* ]] && nocall'
run -x
check "3 -x exits 2, no side effects" '[ $rc -eq 2 ] && [[ "$out" == *"unknown option"* ]] && nocall'
run "--help me"
check "4 option-like first arg with text is refused" '[ $rc -eq 2 ] && nocall'
run "#5 work"
check "5 numbered line works, syncs board" '[ $rc -eq 0 ] && [ "$(cat "$CALLS")" = "sync-now" ] && grep -rq "#5 work" "$STATE_DIR"'
run "Self-review"
check "6 no number still goes to ensure (#417)" '[ $rc -eq 0 ] && grep -q "^ensure Self-review" "$CALLS"'
run ""
check "7 empty clears" '[ $rc -eq 0 ]'
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
