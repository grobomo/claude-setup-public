# 0131: a flag wait outlives the handling of its card
<!-- Index: RCA 0131: flag waits in the manager-wait meter stay open after the card is handled || a wait ended only on an answer row, not on card state (#4583) -->

Found: 2026-12-31, planner draft dl-579800c8, card #4583 (part of #1728). Fix: tools/journal-flag-waits ends a wait from card state.

## Symptom
The meter of #4067 counts a worker FLAG as a manager wait from the flag row until an "answer" row. Cards handled by another path (closed, moved to Verify or Done, or labelled blocked) write no answer row, so their wait stays open and the meter overstates the wait.

## Cause chain
1. Why does a wait stay open? tools/journal-flag-waits ends it only when the card's newest flag row is followed by an answer row.
2. Why is no answer row written? Only tools/answer-flag writes one. Other paths (manager closes the card, a merged PR moves it to Verify, a block label) never call it.
3. Why was it built so? #4378 copied the router's own rule (newest flag after newest answer), which is about routing, not about whether the card still waits on the manager.
4. Why did nothing catch it? The test covered only the flag and answer rows, never the card's state.

## Options
- A: every handling path writes an answer row. Many writers, each can forget.
- B (chosen): the job reads the router's cards copy and ends the wait when the card is closed, in Verify or Done, or blocked. One reader, no new writer, no gh call.

## Prevention
Test case in tests/test_journal_flag_waits.sh: closed, Verify, Done and blocked fixture cards end their wait; an open Queued card does not; a mutation that drops the card-state check fails it. With no copy younger than JFW_CARDS_MAX_S (600 s) only answer rows end a wait.
