#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# #4763: the pin word gate must not strand a merged card (PR 3857, #4288).
# A: before merge the sweep sends a PR whose How to test says "pinned"
#    back once; quoted words pass; a body edit clears it.
# B: board verify (relayed worker steps) is not refused for the word,
#    the manager's own secretary say still is.
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
export SWEEP_NO_RECHECK_S=0
M='<!-- manager: changes -->'
body() { printf '{"body":"## How to test\\n\\n%s\\n\\nTap ok if it works, problem if not."}' "$1" >"$T/body.json"; }
reset; body "1. Open the pinned card's card."; go # retired-ok
t "A1 pinned in steps: no merge" '! merged'
t "A2 one send-back, marker last, says assign" '[ "$(grep -c "^say " "$T/say.log")" = 1 ] && grep -q "says pin" "$T/say.log" && grep -q "Say assign" "$T/say.log" && [ "$(tail -n1 "$T/say.log")" = "$M" ]'
go
t "A3 same text next tick: no second post, still no merge" '! merged && [ "$(grep -c "^say " "$T/say.log")" = 1 ]'
reset; body 'Run `pin X` and say "pinned" then assign it.'; go
t "A4 quoted or backticked: merged, no send-back" 'merged && ! grep -q "says pin" "$T/say.log" 2>/dev/null'
reset; body "1. Open the pin-sha-4 card."; go
t "A5 hyphenated key passes" 'merged'
reset; echo '{"body":"## Plan\nthe pinned one\n\n## How to test\n\n1. Open the card."}' >"$T/body.json"; go
t "A6 word outside How to test: merged" 'merged'
# body edited after the send-back: the send-back is cleared (no push needed)
reset; body "1. Open the assigned card."
export RP_JSON='[{"number":12,"changes":true,"ask":"Merge sweep: not merged at commit abc: the How to test section says pin, pinned or unpin."}]'
go
t "A7 body fixed, send-back was ours: merged" 'merged'
reset; body "1. Open the pinned card."; go # retired-ok
t "A8 body still has the word, send-back was ours: held" '! merged'
export RP_JSON='[{"number":12,"changes":false}]'

# B: real secretary, board verify
S=$D/tools/secretary; B=$D/tools/board
export CLAUDE_AGENT=claude REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD='' BOARD_SNAPSHOT=$T/snap
printf "#!/bin/sh\nexit 0\n" >"$T/bin/gh2"; chmod +x "$T/bin/gh2"
printf 'REPO=o/r\nPUBLIC_REPO=o/code\n' >"$T/b.env"
STEPS="How to test #5:
1. Open the pinned card's card. (retired-ok)
Tap ok if it works, problem if not."
# post_test_steps is what board verify calls; it needs no board state
out=$(SECRETARY=$S GH=$T/bin/gh2 BOARD_CONFIG=$T/b.env python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("board", sys.argv[1]); sp = u.spec_from_loader("board", l)
b = u.module_from_spec(sp); l.exec_module(b)
b.Board.post_test_steps(None, 5, sys.argv[2])' "$B" "$STEPS" 2>&1); rc=$?
t "B1 board verify steps with the word: not refused (rc 0, no output)" '[ $rc = 0 ] && [ -z "$out" ]'
out=$(GH=$T/bin/gh2 $S say --no-ask o/r#5 "the pinned card" 2>&1); rc=$? # retired-ok
t "B2 manager say with the word: still refused" '[ $rc = 2 ] && [[ $out == *assign* ]]'
out=$(SECRETARY=$S GH=$T/bin/gh2 BOARD_CONFIG=$T/b.env "$B" block 5 "waits on the pinned #7" 2>&1); rc=$?
t "B3 board block reason typed by the manager: still refused" '[ $rc = 2 ]'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
