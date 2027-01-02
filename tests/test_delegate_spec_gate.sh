#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4759: tools/delegate refuses a text start-planner-run's fast path
# would not post; --draft lets it through and marks the row.
# Run: bash tests/test_delegate_spec_gate.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
rows() { cat "$STATE_DIR/delegate.jsonl" 2>/dev/null | wc -l; }
FULL='Plan: add a count. Step 1: write it. Files: a.py, b.sh. Done when: the test passes.'
tools/delegate "Plan: add a count. Steps: 1. write it." 2>"$D/e"; rc=$?
t "Steps: 1. text refused rc 2 ($rc)" [ "$rc" = 2 ]
t "names Files and Done when" grep -q 'Files.*Done when' "$D/e"
t "prints a template" grep -q 'template: Plan:' "$D/e"
t "no row written" [ "$(rows)" = 0 ]
tools/delegate "check the backup timer today" 2>/dev/null; rc=$?
t "plain text refused rc 2 ($rc)" [ "$rc" = 2 ]
tools/delegate "$FULL" >"$D/o"; rc=$?
t "full spec accepted ($rc)" [ "$rc" = 0 ]
t "full spec row has no draft" bash -c '! grep -q "\"draft\"" "$1"' _ "$STATE_DIR/delegate.jsonl"
tools/delegate "p0-support:x $FULL" >/dev/null; rc=$?
t "p0-support tag then Plan accepted ($rc)" [ "$rc" = 0 ]
tools/delegate --draft "check the backup timer today" >/dev/null; rc=$?
t "--draft lets plain text through ($rc)" [ "$rc" = 0 ]
t "draft row marked" grep -q '"draft": true' "$STATE_DIR/delegate.jsonl"
t "3 rows" [ "$(rows)" = 3 ]
exit $fail
