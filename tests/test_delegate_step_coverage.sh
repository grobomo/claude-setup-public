#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for delegate --done KEY --steps BODY (#4774).
# Run: bash tests/test_delegate_step_coverage.sh
cd "$(dirname "$0")/.." || exit 1
X=$(realpath tools/delegate)
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
K=$("$X" "Build it. Plan: 1. copy steps to the card 2. check at close 3. backfill old cards" --draft)
B=$D/body
printf 'Step 1: this card (PR #12)\nStep 2: card #99\n' >"$B"
err=$("$X" --done "$K" --steps "$B" 2>&1); rc=$?
t "step 3 unmarked: rc 2 ($rc)" [ "$rc" = 2 ]
t "message names step 3" grep -q "step 3 has no mark" <<<"$err"
t "no done row written" [ -z "$(grep "\"done\"" "$STATE_DIR/delegate.jsonl")" ]
echo 'Step 3: skip: not needed' >>"$B"
"$X" --done "$K" --steps "$B" >/dev/null; rc=$?
t "skip reason closes ($rc)" [ "$rc" = 0 ]
t "done row written" grep -q '"done"' "$STATE_DIR/delegate.jsonl"
printf 'Step 1: this card\nStep 2: card #9\nStep 3: skip: x\n' >"$B"
err=$("$X" --done "$K" --steps "$B" 2>&1); rc=$?
t "this card without evidence refused ($rc)" [ "$rc" = 2 ]
t "message says no evidence" grep -q "step 1 says this card but has no evidence" <<<"$err"
"$X" --done "$K" 2>/dev/null; rc=$?
t "no --steps on a stepped delegate refused ($rc)" [ "$rc" = 2 ]
K2=$("$X" "Just one job, no steps here" --draft)
"$X" --done "$K2" >/dev/null; rc=$?
t "no steps: closes without --steps ($rc)" [ "$rc" = 0 ]
"$X" "a b" --draft --steps "$B" 2>/dev/null; rc=$?
t "--steps without --done rc 2 ($rc)" [ "$rc" = 2 ]
printf '#!/bin/bash\ncat %s\n' "$B" >"$D/bodycmd"; chmod +x "$D/bodycmd"
printf 'Step 1: card #1\n' >"$B"
out=$(python3 -I tools/delegate_steps.py --backfill "$STATE_DIR" "$D/bodycmd"); rc=$?
t "backfill lists gap ($rc)" [ "$rc" = 1 ]
t "backfill names key and step 2" grep -q "^$K: step 2 has no mark" <<<"$out"
exit $fail
