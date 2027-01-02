#!/usr/bin/env bash
# shellcheck disable=SC2034
# Tests for tools/doing (#4623): a step card of a card a worker is assigned
# to is refused for everyone but that worker.
# Usage: bash tests/test_doing_refuses_assigned_steps.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_AGENT=claude
export BOARD_CONFIG=$T/board.env
echo REPO=o/r > "$BOARD_CONFIG"
printf '#!/bin/sh\nexit 0\n' > "$T/board"
chmod +x "$T/board"
export BOARD_CMD=$T/board
mkdir "$T/bin"
printf '#!/bin/sh\n[ "${GHRC:-0}" = 0 ] || exit "$GHRC"\ncase "$*" in *"issue view"*) for l in manager ${LABELS-}; do echo "label:$l"; done; echo "${TITLE-t}"; echo "${BODY-b}" ;; esac\n' > "$T/bin/gh"
chmod +x "$T/bin/gh"
export PATH=$T/bin:$PATH
fail=0
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1: $out"; fail=1; fi; }
run() { rm -rf "$STATE_DIR"; mkdir -p "$STATE_DIR/ASSIGN"
  echo 1199 > "$STATE_DIR/ASSIGN/claude6"
  out=$("$ROOT/tools/doing" "$@" 2>&1); rc=$?; }
export CLAUDE_STATUS_NAME=manager
LABELS="assign-of-1199" run "#9 x"
check "1 assign-of label refused for the manager" '[ $rc -eq 1 ] && [[ $out == *"step of #1199, assigned to claude6"* ]] && ! grep -rq "#9 x" "$STATE_DIR" 2>/dev/null'
LABELS="assign-of-1199" run --take "#9 x"
check "2 --take does not override" '[ $rc -eq 1 ]'
BODY=$'text\n(Part of #1199)' run "#9 x"
check "3 part-of body refused" '[ $rc -eq 1 ] && [[ $out == *"#1199"* ]]'
TITLE="#9 fix from #1199" run "#9 x"
check "4 from #N in title refused" '[ $rc -eq 1 ]'
BODY="part of #1200" LABELS=assign-of-1200 run "#9 x"
check "5 unassigned parent allowed" '[ $rc -eq 0 ] && grep -rq "#9 x" "$STATE_DIR"'
BODY="see #1199 in passing" run "#9 x"
check "6 passing mention allowed" '[ $rc -eq 0 ]'
export CLAUDE_STATUS_NAME=claude6
LABELS="assign-of-1199" BODY="part of #1199" run "#9 x"
check "7 the assigned worker is allowed" '[ $rc -eq 0 ] && grep -rq "#9 x" "$STATE_DIR"'
export CLAUDE_STATUS_NAME=manager
LABELS="assign-of-1199" GHRC=1 run "#9 x"
check "8 gh down: warn, go on" '[ $rc -eq 0 ] && [[ $out == *"could not read labels"* ]]'
exit $fail
