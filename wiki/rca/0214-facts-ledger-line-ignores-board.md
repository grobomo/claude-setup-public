# RCA: the SESSION FACTS delegate-ledger line counted hand-made cards as pending (#4871)
<!-- Index: RCA: facts delegate-ledger line ignored board cards || fixed in #4871, part of #4834 -->

Found: 2027-01-01, delegate dl-84147f4b. Part of #4834.

## Symptom
The facts line "Delegate ledger" said 765 pending with OVER 60 and named a key 7316 min old, whose cards exist and are closed. With board titles (`tools/delegate-ledger --titles`) 511 of those were carded; 254 were truly pending.

## 5 whys
1. Why a false alarm? The ledger state came only from delegate.jsonl and delegate-cards.jsonl; a card made by hand has no row there.
2. Why no board titles? show-session-facts.sh ran `delegate-ledger --summary` with no --titles.
3. Why not? The facts hook has a time budget and no gh; the #4834 author kept the call cheap and the --titles option was only tested by hand.
4. Why unnoticed? The test checked only that the line appears, not its count.
5. Why no cheap source? Nobody saw that the facts hook already reads the board's saved copy (cards-v2.json, no gh) for other lines.

## Options
A: run gh for titles in the hook (slow, breaks the budget). B: write a titles file from the copy in the hook (extra step, temp file). C: `--cards-cache FILE` in the tool reads the saved copy itself (chosen). No Reddit (internal).

## Fix
`tools/delegate-ledger --cards-cache FILE`; show-session-facts.sh passes the copy it already uses (BOARD_CARDS_CACHE). A missing or unreadable copy means no board read, as before. Test: tests/test_delegate_ledger.sh, a key carded only by a closed board title is not pending.

## System that prevents it
Enforced by: tests/test_delegate_ledger.sh (a board-only card must not be pending in the facts line)
Proof signal: false OVER 60 alarms from hand-made cards per week: 0
Check: bash tests/test_delegate_ledger.sh
