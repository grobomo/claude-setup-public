#!/bin/bash
# shellcheck disable=SC2016,SC2028,SC2034,SC2154  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4549: the merge sweep takes Verify steps from a How to test, Test,
# Tests or Testing heading (any case; How to test wins, else the
# first one with text); with
# none it moves the card --no-test and queues no alert.
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0
noalert() { ! grep -q add-local "$T/say.log" 2>/dev/null; }
for h in "How to test" "Test" "Tests" "Testing" "TESTING" "test:"; do
  reset
  echo '{"body":"## Plan\nx\n\n## '"$h"'\n\nstep-'"${#h}"'\n\n## Diff\nstat"}' >"$T/body.json"; go
  t "heading '$h': verify --test with its steps" 'grep -q "^verify 324 --test " "$T/board.log" && grep -q "step-${#h}" "$T/steps.txt" && ! grep -q stat "$T/steps.txt"'
  t "heading '$h': no alert" noalert
done
reset; echo '{"body":"## Test\n\n## How to test\n\nreal step"}' >"$T/body.json"; go
t "empty Test, then How to test: How to test used" 'grep -q "real step" "$T/steps.txt"'
reset; echo '{"body":"## Test\n\npass=9\n\n## How to test\n\nreal step"}' >"$T/body.json"; go
t "Test output first, then How to test: How to test wins" 'grep -q "real step" "$T/steps.txt" && ! grep -q pass=9 "$T/steps.txt"'
reset; echo '{"body":"## Tests\n\n## Testing\n\nlater step"}' >"$T/body.json"; go
t "empty Tests, then Testing: first with text wins" 'grep -q "later step" "$T/steps.txt"'
reset; echo '{"body":"## Test output\n\npass=3\n\n## Diff\nstat"}' >"$T/body.json"; go
t "Test output is not a steps heading" 'grep -q "^verify 324 --no-test " "$T/board.log"'
for b in '## Plan\nx' '## Plan\nx\n\n## Testing\n\n'; do
  reset; echo '{"body":"'"$b"'"}' >"$T/body.json"; go
  t "no heading with text: --no-test names the headings" 'grep -q "^verify 324 --no-test .*Testing section" "$T/board.log"'
  t "no heading with text: no add-local call at all" noalert
  t "no heading with text: one sweep log line" '[ "$(grep -c "merged, no How to test" <<<"$out")" = 1 ]'
done
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
