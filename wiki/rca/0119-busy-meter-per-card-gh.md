# RCA: Symptom: measure-worker-busy --json --causes took minutes on a big ...
<!-- Index: RCA: Symptom: measure-worker-busy --json --causes took minutes on a big ... || #4536 -->

## Symptom
Symptom: measure-worker-busy --json --causes took minutes on a big tick log. Cause chain: p0_cards asked gh once per card the board copy lacked, for every card in the whole log (not only the window), once per worker, each call up to 20 s. Why not caught: tests used 3 cards. Fix: one batched gh issue list per process, only cards with a run in the window; failure keeps p0 ?. Test: 5000 events, 1 s gh stub, 20 s limit (#4536).

## Timeline
- #4508 (#4038): the busy meter began reading P0 card labels from the board copy by default, falling back to one gh call per card the copy lacked.
- A big tick log made `measure-worker-busy --json --causes` take minutes (#4536).
- #4536 (#4051): one batched gh read, limited to cards with a run in the window.

## Cause chain (5 whys)
1. The command took minutes: it made many gh calls, each up to 20 s.
2. Why many: p0_cards asked gh once per card the board copy lacked.
3. Why so many cards: it looked at every card in the whole log, not only the window.
4. Why repeated: it ran once per worker, so the same cards were fetched again.
5. Why written so: the fallback was designed for a few missing cards, with no bound on the count.

## Why tests missed it
Tests used 3 cards, so a per-card call cost nothing. No test had a big log or a slow gh.

## Why nobody noticed sooner (missing alarm?)
The meter is run by hand and on timers with no duration check, so growth in the log only showed as slowness. Nothing timed the command.

## Fix
One batched `gh issue list` per process, only for cards with a run in the window. If gh fails, p0 shows `?` instead of a wrong number.

## Prevention
A scale test: 5000 events and a gh stub that sleeps 1 s must finish under 20 s (tests/test_measure_worker_busy.sh). Per-item external calls in a loop over a log now count as a review smell.
