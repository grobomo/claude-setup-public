#!/usr/bin/env bash
# shellcheck disable=SC2034
# Tests for tools/doing (#4184): a tracking card is refused.
# Usage: bash tests/test_doing_tracking_refused.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=tester CLAUDE_AGENT=claude
export BOARD_CONFIG=$T/board.env
echo REPO=o/r > "$BOARD_CONFIG"
printf '#!/bin/sh\nexit 0\n' > "$T/board"
chmod +x "$T/board"
export BOARD_CMD=$T/board
mkdir "$T/bin"
printf '#!/bin/sh\n[ "${GHRC:-0}" = 0 ] || exit "$GHRC"\ncase "$*" in *"issue view"*) printf "label:%%s\\n" $LABELS ;; esac\n' > "$T/bin/gh"
chmod +x "$T/bin/gh"
export PATH=$T/bin:$PATH
fail=0
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1: $out"; fail=1; fi; }
run() { rm -rf "$STATE_DIR"; out=$("$ROOT/tools/doing" "$@" 2>&1); rc=$?; }
LABELS=$'tracking\nmanager' run "#9 x"
check "1 tracking refused with hint, no status" '[ $rc -eq 1 ] && [[ $out == *"board add Now \"TASK (part of #9)\" --manager"* ]] && [ ! -e "$STATE_DIR" ]'
LABELS=tracking run --take "#9 x"
check "2 --take does not override" '[ $rc -eq 1 ] && [ ! -e "$STATE_DIR" ]'
LABELS=manager run "#9 x"
check "3 no label: accepted" '[ $rc -eq 0 ] && grep -rq "#9 x" "$STATE_DIR"'
LABELS=tracking GHRC=1 run "#9 x"
check "4 gh down: warn, go on" '[ $rc -eq 0 ] && [[ $out == *"could not read labels"* ]]'
exit $fail
