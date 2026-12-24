# 0204 Phase 5 open questions 1-7 answered (#2652)
<!-- Index: 0204 Phase 5 open questions answered || accepted -->
Topics: workers wiki-and-docs

Status: accepted 2026-12-24. Part of #1728. Answers the manager gave to "Open questions for the manager" in [the Phase 5 plan](../plans/rebuild-phase-5.md).

## Context
The Phase 5 plan moves three role pairs (replies, review and merge, builds and planning) from the old timers and scripts to the hub, one pair at a time, behind a switch (`tools/cutover PAIR old|shadow|new`). The plan ended with seven open questions that change what the step cards build. The manager answered all seven. This record fixes the answers so a worker card can cite one number.

## Question 1: retire as "no-op on the switch, delete after the clean days"
- Options: (a) delete the old part on cut-over day, as the master plan orders; (b) make it a no-op under the `new` switch and delete it after 3 clean days.
- Choice: (b). Yes.
- Why: a switch back then takes one tick and needs no restore of deleted code. The cost is a few days of dead code, which the delete steps (9, 13, 17) remove.

## Question 2: mirror the verdict until Phase 6
- Options: (a) stop writing the old "Manager: OK" review comment at cut-over; (b) keep mirroring it to GitHub until Phase 6.
- Choice: (b). Yes.
- Why: the guard hooks (`guard-protected-merge.py`) read that comment, so dropping it would open or block merges. Mirroring costs one outbox write.

## Question 3: the sync shim
- Options: (a) a small shim that calls `tools/board` from hub state in Phase 5; (b) pull Phase 6's board sync forward.
- Choice: (a), the shim.
- Why: it adds no second board writer and is a few lines (step 15). Phase 6 stays where it is.

## Question 4: how "workers busy" is counted
- Options: (a) raw busy time only; (b) busy only while a ready task exists, with raw busy shown beside it.
- Choice: (b). Yes.
- Why: an empty queue is not idleness, so counting it would make the target look worse without any real loss. Raw busy beside it keeps the number honest.

## Question 5: agreement bars
- Options: 90% (replies) and 85% (review) with 0 `unsafe` everywhere; a looser 85% for replies; or no `unsafe` limit above 0.
- Choice: accept 90%. 85% and a non-zero `unsafe` limit are unsafe and are not allowed.
- Why: `unsafe` means a draft the claim gate refused or a made-up deadline, so one is already a reason to stop. A lower bar lets wrong replies and verdicts pass the shadow gate. The gate still needs the floor of 20 items or 24 h.

## Question 6: keep the wake timer until pair 3
- Options: (a) retire `claude-wake.timer` and the idle flag when replies move, as master section 13 says; (b) keep the timer until pair 3 and no-op only its reply part at pair 1.
- Choice: (b). Yes.
- Why: the timer still wakes the manager for reviews and builds until pairs 2 and 3 move. Removing it early would leave those unwoken.

## Question 7: who flips each switch
- Options: (a) a worker card filed after the gate report; (b) the manager, by hand.
- Choice: (b). The manager flips each switch and adds a changelog row each time.
- Why: a cut-over is live and hard to undo quickly; a human reads the gate report first. The changelog row keeps the server change tracked.

## Also decided: pair 1 waits for the hub-token card
Pair 1 (replies) stays on `old` until the hub-token card is deployed. Why: replies need the hub write token on the live host; without it the shadow and the cut-over cannot write to the hub. Shadow work and tests may go on in the meantime, but the manager does not flip `replies` to `shadow` or `new` before that deploy.

## Not changed
No accepted record is edited. The plan page now links here under its open questions.
