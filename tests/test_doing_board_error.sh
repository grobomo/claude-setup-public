#!/usr/bin/env bash
# Tests for #2952: a board failure is named, not "not an open card".
# Usage: bash tests/test_doing_board_error.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=tester
export CLAUDE_AGENT=claude2 DOING_SYNC_TIMEOUT=2
mkdir "$T/bin"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/gh"; chmod +x "$T/bin/gh"
export PATH=$T/bin:$PATH
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1))
  else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
fake() { printf '#!/bin/sh\n[ "$1" = is-open ] || exit 0\necho "%s" >&2\nexit %s\n' "$2" "$1" >"$T/board"
  chmod +x "$T/board"; }
export BOARD_CMD=$T/board
run() { out=$("$ROOT/tools/doing" "$@" 2>&1); rc=$?; }

fake 2 "GraphQL: Could not resolve to a Repository"
run "#7 work"
check "1 exit 2: board text and exit code shown, refused" \
  '[ $rc -eq 1 ] && [[ $out == *"Could not resolve"* ]] && [[ $out == *"exit 2"* ]] && [[ $out != *"not an open card"* ]]'
fake 1 "board: #7 is closed"
run "#7 work"
check "2 exit 1: reason shown, then not an open card" \
  '[ $rc -eq 1 ] && [[ $out == *"#7 is closed"* ]] && [[ $out == *"not an open card"* ]]'
fake 3 "board: cannot read o/r: x"
run "#7 work"
check "3 exit 3: reason shown, goes on" \
  '[ $rc -eq 0 ] && [[ $out == *"cannot read o/r"* ]] && [[ $out == *"could not check"* ]]'

# board itself: an unreadable repo is 3 (could not check), a missing issue 1
printf 'REPO=o/r\n' >"$T/board.env"
mk() { printf '#!/bin/sh\necho "%s" >&2\nexit 1\n' "$1" >"$T/gh2"; chmod +x "$T/gh2"; }
bo() { out=$(GH=$T/gh2 BOARD_CONFIG=$T/board.env BOARD_REPO='' MANAGER_REPO='' REPO='' \
  "$ROOT/tools/board" is-open 7 2>&1); rc=$?; }
mk "GraphQL: Could not resolve to a Repository with the name 'o/r'. (repository)"
bo
check "4 board: unreadable repo -> 3, names it" '[ $rc -eq 3 ] && [[ $out == *"cannot read o/r"* ]]'
mk "GraphQL: Could not resolve to an issue or pull request with the number of 7."
bo
check "5 board: missing issue -> 1" '[ $rc -eq 1 ] && [[ $out == *"not an issue in o/r"* ]]'
echo "pass=$pass fail=$fail"
[ $fail -eq 0 ]
