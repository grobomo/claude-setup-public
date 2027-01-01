#!/bin/bash
# Tests for the RCA gate in tools/delegate (#4005, decision 0277).
# Run: bash tests/test_delegate_rca_gate.sh [DELEGATE]
cd "$(dirname "$0")/.." || exit 1
X=${1:-tools/delegate}
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
rows() { cat "$STATE_DIR/delegate.jsonl" 2>/dev/null | wc -l; }
"$X" --draft "Fix the broken timer" 2>"$D/e"; rc=$?
t "fix without RCA rc 2 ($rc)" [ "$rc" = 2 ]
t "reason mentions RCA" grep -q RCA "$D/e"
t "reason is one line" [ "$(wc -l <"$D/e")" = 1 ]
t "nothing filed" [ "$(rows)" = 0 ]
"$X" --draft "a BUG in the timer" 2>/dev/null; rc=$?
t "bug uppercase rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft "Fix timer. RCA: none" 2>/dev/null; rc=$?
t "RCA none no reason rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft "Fix timer. RCA: none only a typo" 2>/dev/null; rc=$?
t "RCA none 3 words rc 0 ($rc)" [ "$rc" = 0 ]
"$X" --draft "Fix timer. RCA: wiki/rca/9999-nope.md" 2>/dev/null; rc=$?
t "RCA missing file rc 2 ($rc)" [ "$rc" = 2 ]
"$X" --draft "Fix timer. RCA: wiki/rca/0001-secretary-since-mark-stuck.md" >/dev/null 2>&1; rc=$?
t "RCA existing file rc 0 ($rc)" [ "$rc" = 0 ]
"$X" --draft "Add a prefix feature to the timer" >/dev/null 2>&1; rc=$?
t "no bug word rc 0 ($rc)" [ "$rc" = 0 ]
exit $fail
