# RCA: Remote workers ran P0 cards but the busy meter showed p0 0%
<!-- Index: RCA: Remote workers ran P0 cards but the busy meter showed p0 0% || #4644 -->

## Symptom
fleet-busy.cache showed claude5 busy 65%, runs 17, p0busy 0%, while claude5 ran P0 cards #4601 and #4523 in that window (card #4644, planner draft dl-f12baac9).

## Timeline
- #4453 added p0busy to tools/measure-worker-busy: minutes on runs "route-N" where N is a P0 card.
- Remote hosts report runs through worker-ctl `runs`; their rows name a card run by its bare number ("4317").
- From then on every remote P0 run was dropped from p0busy; busy % and run counts were right, which hid it.

## Cause chain (5 whys)
1. Why p0busy 0 for claude5? Its run ids never matched `route-(\d+)`.
2. Why not? Remote rows carry the bare card number; only local as-USER.log rows say route-N.
3. Why did the meter not map them? remote_events copied ids as-is; the P0 code assumed one id form.
4. Why two forms? worker-ctl and the local runner log grew separately; no shared id contract.
5. Why did it ship? The P0 matching regex was written twice (the label scan and the interval filter) against the local form only.

## Why tests missed it
tests/test_measure_worker_busy.sh feeds the P0 cases only through the local log (route-1, route-2). Its fake remote host sends id 7 but no P0 label and no p0 assertion for it, so a remote P0 case never existed. The test copied the shape of the code under test instead of the shape of live remote data.

## Why nobody noticed sooner (missing alarm?)
p0 0% is a plausible value (a worker may truly run no P0 card), so no check flags it. Nothing compares p0busy with the cards a worker is known to have run.

## Fix
tools/measure-worker-busy: one normaliser run_id() at the remote boundary (bare N -> route-N) and one card_of() helper with the only route-N regex, used by both the label scan and the p0busy filter (#4644).

## Prevention
tests/test_measure_worker_busy_remote_p0.sh feeds bare remote ids: a P0 one must count, a non-P0 one must not, local route-N unchanged. Lesson wiki/lessons/4644-normalise-ids-at-the-boundary.md: test fixtures for remote input copy the live remote row shape.
