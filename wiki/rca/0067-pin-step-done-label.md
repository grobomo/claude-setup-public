# 0067: pin-step "done" meant any open PR, so a run that pushed nothing read as done
<!-- Index: RCA 0067: pin-step done label || pin_step_check called any OPEN or MERGED PR done; a run that pushed nothing looked fine (#4168, part of #1728; adds a why to RCA 0057) -->

Case #4168. Extends RCA 0057 (answers called the idle worker fine).

## Symptom
- RCA 0057: 13 pin-step runs of claude6 on #1199 ended in 2 to 9 minutes; 3 were labelled "done".
- A red PR (3729) sat open while 3 claude6 runs pushed nothing. Each run still counted as done because that open PR existed.

## Cause chain
1. Why "done"? pin_step_check set done if any OPEN or MERGED PR of the worker for the card existed.
2. Why was that wrong? The PR may predate the run. Existence says nothing about what the run did.
3. Why not caught? The test (R5) used a PR with no dates, so it could not tell old from new.
4. Why did it matter? "done" does not hold the next run, and the answers read it as healthy.

## Fix
done only if the run left new work: a PR merged since start, or a PR with a non-merge commit newer than start (pushed_to_pr, #1518; a new PR has one). Otherwise "stuck", which holds the next run for PIN_STEP_RETRY_MIN. Test R5b; mutation: back to "any OPEN" fails R5b.

## Not done (plan step 3)
Giving a pinned worker its own red sent-back PR as the pin-step task is not small: it changes the route-start prompt and the choice of task. Split to a new card.
