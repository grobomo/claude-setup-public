# RCA: the P0 support watch drops a key as soon as the planner makes it a card
<!-- Index: RCA: p0-support drops carded keys || #4631 -->

## Symptom
Right after the planner turned a delegate key into a card, the watch said "none for approval-age" and asked for a new delegate. That makes twin cards for one signal (#4613 already worked it) (card #4631, part of #1728).

## Cause chain (5 whys)
1. Why a new delegate request? open_keys() in modules/claude/continuous-work/p0-support.py skipped any key that a card title names.
2. Why that rule? It meant "the planner has taken it"; the key left the delegate list.
3. Why is that wrong? The card is the cover now, but the code treated it as no cover at all.
4. Why not just count every card? A stale card (stuck, forgotten) would hide the signal for good.
5. Why was it not tested? Test 11 asserted the old behaviour ("a card names the key: it no longer covers").

## Fix (#4631)
- A key named by an open card (not Done or Verify) stays covered while the card is within an age cap: P0_CARD_MAX_H, default 24 h. Age counts from status_at, else updated.
- Past the cap, closed, Done, Verify, or with no readable time: not covered, the signal shows again. A key no card names is covered as before.
- Tests 11a-11g; a mutation that drops the cap is caught by 11b.

## Still open
- "updated" resets on any edit, so a card that keeps being touched stays covered; status_at (not yet written by tools/board, see RCA 0146) would fix it.
