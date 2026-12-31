# RCA: Symptom: measure-worker-busy --json --causes took minutes on a big ...
<!-- Index: RCA: Symptom: measure-worker-busy --json --causes took minutes on a big ... || #4536 -->

## Symptom
Symptom: measure-worker-busy --json --causes took minutes on a big tick log. Cause chain: p0_cards asked gh once per card the board copy lacked, for every card in the whole log (not only the window), once per worker, each call up to 20 s. Why not caught: tests used 3 cards. Fix: one batched gh issue list per process, only cards with a run in the window; failure keeps p0 ?. Test: 5000 events, 1 s gh stub, 20 s limit (#4536).

## Timeline
TODO

## Cause chain (5 whys)
TODO

## Why tests missed it
TODO

## Why nobody noticed sooner (missing alarm?)
TODO

## Fix
TODO

## Prevention
TODO
