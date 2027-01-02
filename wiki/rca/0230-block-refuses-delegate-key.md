# RCA: board block refused a wait on a delegate key (#4948)
<!-- Index: RCA: board block refuses a delegate key || fixed in #4948, part of #1728 -->

Symptom: 23:37 CST, `board block 3508 "Waits on delegates: dl-4499ebef ... dl-e0afd0e1"` was refused (exit 2, "say what it waits on"). Both keys had no card yet, so #3508 stayed unblocked and the Stop hook kept sending the manager back to it (context growth toward auto-compact).

Cause chain:
1. `block_refs.block_note` accepts only `#N` or `PR N`.
2. Why: #1675 made the note machine-readable for unblock-cards, which can look up only a card or a PR; a free-text reason had left cards blocked forever (#1661, #1670).
3. Why no path for a delegate: a delegate (`tools/delegate`) is a ledger row in delegate.jsonl, not a card, until file-delegate-cards files it. #1675 assumed every blocker is a card or PR.
4. Why nothing caught it: no test covered a blocker that is not yet a card.

Fix: `block` accepts `dl-XXXXXXXX` when the key is in delegate.jsonl (open or done; unknown is refused, fail closed). unblock-cards lifts the block when every named key has a done row (and every #N / PR N is done). Tests: B15-B17 (tests/test_board_block_ref.sh), U-dl1..4 (tests/test_unblock_cards.sh).

Not covered: a key whose card is closed but whose ledger row is not marked done. `delegate --done` (which retires the card) is the lift signal.

## System that prevents it
Enforced by: tests/test_board_block_ref.sh (B15-B17) and tests/test_unblock_cards.sh (U-dl1..4)
Proof signal: board block refusals naming a ledger key per week: 0
Check: bash tests/test_board_block_ref.sh
