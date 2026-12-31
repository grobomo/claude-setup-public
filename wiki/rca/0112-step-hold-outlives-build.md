# RCA: a step-key hold outlived the build of its card (#4506)
<!-- Index: RCA: step-key hold outlives build || #4506, part of #1728 -->

## Symptom
A step key held on file overlap (#4247) stayed out of P0 supply while its holding card sat in Verify. Verify means the work is done and merged; qa-close closes the card later (tools/board:1278). Read from code, not a live run: split_key_skipped passed every OPEN card to `p0_step.py hold --open`, and a Verify card is still OPEN.

## 5 whys
1. Why did the key wait? p0_step.py keeps a hold while any holding card is in --open.
2. Why was a Verify card in --open? The router built the list from state == OPEN only.
3. Why only state? #4247 wanted "the overlapping work has closed" and the board's open state was the nearest field.
4. Why does it matter? The overlap is gone once the PR merged (card moves to Verify), but the key waits for qa-close, which can take long.
5. Why no test? The fixture cards had no status, so the router case could not tell Verify from Now.

## Options
Reddit: not asked (internal state). A: time limit on holds (rejected: frees a key while the overlapping PR is still open). B: new status argument for p0_step.py (rejected: changes the command line for one caller). C: router builds --open from open cards whose status is not Verify (chosen).

## Decision on other statuses
Parked, Waiting on user and Pending approval keep the hold: their PR may still be open, so the overlap may be real. Only Verify (work merged) releases. A card with no status also keeps the hold (fail closed).

## Fix
- tools/route-cards-to-workers split_key_skipped: skip cards with status Verify.
- tests/test_p0_step_overlap_hold.sh: one fixture card per status; a Verify holder frees the key, Now/Parked/no-status holders keep it. Mutant: send every open card as --open; the test fails.
- Proof signal: the test, and a key held by a Verify card shows in `p0_step.py free` on the next split.
