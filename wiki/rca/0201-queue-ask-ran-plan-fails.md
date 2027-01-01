# RCA: queue-ask reported FAILED for a plan that already ran
<!-- Index: RCA: queue-ask reported FAILED for a plan that already ran || #4827 -->

## Symptom
run-queue-ask.sh logged FAILED (and raised a #0 alert) at 20:41, 21:42 and 22:57 CST on 2026-12-31 with "check-sudo-plan-fresh: this plan already ran (window 20261231-194532)". Runs between them logged "no change".

## Cause chain (5 whys)
1. Why FAILED? queue_ask in tools/approval-queue called die() when the rebuilt plan's text matched a past gsu window, so the exit code was 1.
2. Why did it reach that check? It only runs after the card-set hash differs from the newest queue-ask mark; a run where the marks match ends early with "no change". Any pass where the restaged hash differs from the newest mark (for example after the withdraw wrote a used-HASH mark) restages and reaches the check again.
3. Why is that a failure? #2223 made the withdraw comment once per plan, but kept exit 1 from the old "refuse the ask" design (#1323), so a known, harmless hold looked like a crash to run-queue-ask.sh.
4. Why an alert? run-queue-ask.sh treats every nonzero exit as a failure (one alert per new error text).
5. Why did nothing catch it? Test 17d/17f asserted exit 1 as the wanted behaviour.
Not verified here: the exact trigger of the "every 4th run" pattern; the worker cannot read the live queue-ask log or the issue comments. The fix removes the failure for every path to the check.

## Fix
A plan that already ran and waits on new steps is a logged hold: it is unstaged, one withdraw comment is posted per plan (this marks the ask for the ran plan stale), the run prints "hold: no ask, ..." and exits 0. run-queue-ask.sh then logs ok and raises no alert. Tests 17d/17f now expect exit 0; tests/test_queue_ask_ran_plan_hold.sh covers the run-queue-ask side.

## System that prevents it
Enforced by: tests/test_queue_ask_ran_plan_hold.sh and tests/test_approval_queue_ask.sh (17d, 17f)
Proof signal: queue-ask FAILED log lines naming already ran, target 0 per day
