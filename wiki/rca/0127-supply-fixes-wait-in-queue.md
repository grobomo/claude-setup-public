# RCA: supply fixes wait in the delegate queue behind older plain keys (#4570)
<!-- Index: RCA: supply fixes wait in queue || fixed in #4570, part of #1728 -->

Found: 2026-12-31, planner draft dl-d81af761. Part of #1728. Follows decision 0310 option (c).

## Symptom
Read from the code, not from a live run: a delegate that fixes the P0 card supply (start-planner-run, p0_step.py, route-start, the claim gate) was served in delegate.jsonl order. p0_step.pick sorts only priority user keys first; start-planner-run takes spec items in feed order. A new supply fix waited behind every older plain key, while decision 0310 (c) said supply keys go first.

## Timeline
- #3868: user keys go first (p0_step sort).
- Decision 0310: option (c) named but not built; (a) was chosen.
- #4570: option (c) built in the collector.

## Cause chain (5 whys)
1. Why did the fix wait? Feed order was file order, oldest first.
2. Why no supply rule? Only the user priority had a field (priority=user); supply had none.
3. Why not in each reader? Two readers (p0_step, start-planner-run): a sort in each would drift.
4. Why was (c) not built with (a)? It does not raise outflow, so it looked second.
5. Why unnoticed? No test fed an old plain key plus a newer supply key through both readers.

## Why tests missed it
The collector tests checked rows, not their order.

## Why nobody noticed sooner (missing alarm?)
No signal measures how long a supply-fix delegate waits. Not added: the word list is a heuristic.

## Fix
src_delegate in modules/runner/collect-planner-feeds sorts once: user keys, supply keys (SUPPLY_WORDS), the rest, each in file order. p0_step.py and start-planner-run are unchanged. Test: tests/runner/test_collect_planner_feeds_supply_order.py; the mutant "drop the sort" fails it.

## Prevention
One named constant holds the word list; a new supply file is added there. Decision 0321 records the choice.
