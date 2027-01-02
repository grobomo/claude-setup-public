# RCA: queue-ask reported FAILED for a plan that already ran
<!-- Index: RCA: queue-ask reported FAILED for a plan that already ran || #4827 -->

## Symptom
run-queue-ask.sh logged FAILED (and raised a #0 alert) at 20:41, 21:42 and 22:57 CST on 2026-12-31 with "check-sudo-plan-fresh: this plan already ran (window 20261231-194532)". Runs between them logged "no change".

## Cause chain (5 whys)
1. Why FAILED? queue_ask in tools/approval-queue called die() when the rebuilt plan's text matched a past gsu window, so the exit code was 1.
2. Why only some runs? Read from the code: queue_ask compares `h` (hash of the ask text: card list, run URL, plan sha256) with the newest `queue-ask:` mark in the issue comments. `h == last` ends early with "no change", before the plan is restaged and before the used check. A run restages only when `h != last`: the card set, the run URL or the plan changed, or the newest mark is a `used-HASH` (written by the withdraw) or `empty`, which never equals `h`. Only a restaged plan reaches plan_used_before(), so only those runs failed. After a withdraw the newest mark is `used-HASH`, so every later run with cards restages; the withdraw comment is skipped (`u == last`) but the die() still ran.
3. Why is that a failure? #2223 made the withdraw comment once per plan, but kept exit 1 from the old "refuse the ask" design (#1323), so a known, harmless hold looked like a crash to run-queue-ask.sh.
4. Why an alert? run-queue-ask.sh treats every nonzero exit as a failure (one alert per new error text).
5. Why did nothing catch it? Test 17d/17f asserted exit 1 as the wanted behaviour, and no test ran run-queue-ask.sh against the real approval-queue.
Not shown by the code: why the live log alternated (FAILED at 20:41, 21:42, 22:57 with "no change" between). The code says a run fails on every restage after the mark turned `used-HASH` unless something (a new ask, the card set or run URL changing back) made `h` equal the newest mark again. The worker cannot read the live log or comments to tell which one happened.

## Fix
A plan that already ran and waits on new steps is a logged hold: it is unstaged, one withdraw comment is posted per plan (this marks the ask for the ran plan stale), the run prints "hold: no ask, ..." and exits 0. run-queue-ask.sh then logs ok and raises no alert. Tests 17d/17f now expect exit 0; tests/test_queue_ask_ran_plan_hold.sh runs the real queue-ask on a used plan 5 times, then run-queue-ask.sh 5 times.

## System that prevents it
Enforced by: tests/test_queue_ask_ran_plan_hold.sh and tests/test_approval_queue_ask.sh (17d, 17f)
Proof signal: queue-ask FAILED log lines naming already ran, target 0 per day
Check: bash tests/test_queue_ask_ran_plan_hold.sh
