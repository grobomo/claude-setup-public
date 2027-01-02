# RCA 0225: done "Manager step from PR N" cards stay open, 116 piled up
<!-- Index: RCA 0225: 116 done manager-step cards stay open, no close path without the user || #4890 -->

Topics: board-and-github workers
Correction: 2027-01-01
Prevents: dl-188684a9
Found: 2027-01-01, card #4890 (part of #4734). Fix: `board close-step` (this PR); caller is card 5 of [scheduled-chore-agents](../plans/scheduled-chore-agents.md).

## Symptom
116 open "Manager step from PR N" cards. The newest close was #3206 on 2026-12-29 05:31 UTC. A step that was done and proved (#4780, proof posted 06:22 CST) still sat in Queued.

## Cause chain (5 whys)
1. Why did the done cards stay open? The only way out is `board verify N`, which needs "How to test" steps and posts them to the user with an ok|problem ask (tools/board, verify). `--no-test` is documented only for routers and gsu passes.
2. Why does a done step need the user? Verify assumes a shipped feature the user can try. A manager step (apply a workflow patch, run a sudo command) has nothing for the user to tap.
3. Why did nobody use the ask? Since 2026-12-28 the user gets no new asks (the no-push rule), so an ask posted now is never answered; the card would wait in Verify, and the manager skipped posting it.
4. Why was the gap not fixed when the no-push rule came? The rule changed who gets pinged, not the close path; no test or check looked at cards whose only exit was an ask.
5. Why unseen? No count of open manager-step cards, and no age alarm: they are plain Queued cards among many, and the sweep that opens them (tools/route-merge-green-prs) never closes them.

## Why tests missed it
Tests cover verify with steps and verify with `--no-test` for routers. None asks "what closes a card that has no user-facing test".

## Fix
`board close-step N --evidence FILE PROOF`: checks the title is "Manager step from PR N" and FILE (kept output of the step) exists and is not empty; posts one proof line with the file name, size and sha256 prefix; moves the card to Verify with no ask. The proof is the newest comment, so `qa-close` closes the card when the watch is due (a user reply still wins). The 116 old cards are not closed by hand: the card 5 chore agent rechecks each step and calls this.

## Prevention
- tests/test_board_close_step.sh with mutations (5 caught: title guard, empty evidence, missing file, blank proof, no-ask path).
- Catalog kind `past_due` (diagnose-only): work left open past the time it should have closed. There is no sensor yet (tests/pain/uncovered.d/0225), so no auto-fix runbook fits; the kind is not `state_mismatch`, whose resync-from-hub would not close anything.
- Card 5 of the chore plan uses the command; a count of open manager-step cards belongs in its health line.

## System that prevents it
Enforced by: tests/test_board_close_step.sh (refuses a card that is not a manager step, a missing or empty evidence file, a blank proof; mutations caught)
Proof signal: open "Manager step from PR N" cards whose step is done: 0 older than 3 days
Check: bash tests/test_board_close_step.sh
