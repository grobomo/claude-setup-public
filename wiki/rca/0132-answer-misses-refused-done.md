# RCA: an answered refused DONE ALREADY row is shown again as a new flag
<!-- Index: RCA: an answered refused DONE ALREADY row is shown again as a new flag || #4584 -->

## Symptom
an answered refused DONE ALREADY row is shown again as a new flag

## Timeline
- #2076: a refused done row (kind done, refused set) is shown to the manager.
- #3464: an answer row settles an earlier row of the same card, but only kind flag.
- #4584 (planner draft dl-9b100fab): found that an answered refused done row stays in the list.

## Cause chain (5 whys)
1. The Stop hook showed a refused DONE ALREADY row after the manager answered it.
2. new_flags() dropped, on an answer row, only earlier rows with kind flag.
3. A refused done has kind done, so it was kept.
4. #3464 was written for worker flags; refused done rows (#2076) were added on another path and nobody joined the two rules.
5. The card match used `==`, so a string card in one row and an int in the other would not match either.

## Why tests missed it
tests/test_stop_refused_done.py tested answer-settles-flag and refused-done-shown separately, never an answer after a refused done.

## Why nobody noticed sooner (missing alarm?)
The repeat only costs the manager a second look; no signal counts re-shown answered rows.

## Fix
new_flags() drops, on an answer row, every earlier row of the same card that is a flag or a refused done. Cards are compared as ints (same_card). Rows written after the answer are still shown. tools/answer-flag needs no change.

## Prevention
New test case test_answer_settles_refused_done_same_card (int card done, string card answer); it fails under the mutation that settles only kind flag rows.
