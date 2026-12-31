# RCA 0129: supply fixes wait in the queue behind plain keys
<!-- Index: RCA 0129: supply fixes wait in the queue || #4578 -->
Topics: workers

Found: 2026-12-31, by the planner draft (dl-e7a65785) for #1728.

## Symptom
Delegate keys that fix the planner, split, filer or claim gate were picked only after older plain keys.

## Cause chain (5 whys)
1. Why did a supply fix wait? pick() sorted only user keys first; the rest kept feed order.
2. Why only user keys? #3868 solved the user's wait; no one marked supply keys as special.
3. Why does the wait matter? Supply keys raise how many keys the pipeline turns out, so each day of delay costs every later key (RCA planner-supply-below-inflow).
4. Why no marker? The feed rows have one priority value, "user", set by the collector; adding another touches collect-planner-feeds.
5. Why not touch it? Open #4570 changes that file, so the marker is a text match in pick() for now.

## Fix
Decision 0322: three bands in pick(); test tests/runner/test_p0_step_supply_first.py.
Later: a `priority` value from the collector, after #4570 merges.
