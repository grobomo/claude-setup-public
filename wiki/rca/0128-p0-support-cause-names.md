# RCA: P0 support watch silent: fleet 44% busy, top cause p0-standby/none-...
<!-- Index: RCA: P0 support watch silent: fleet 44% busy, top cause p0-standby/none-... || #4571 -->

## Symptom
P0 support watch silent: fleet 44% busy, top cause p0-standby/none-startable not matched

## Timeline
- #4497 added the P0 support watch with IDLE_CAUSES = ("p0-standby", "none-startable") matched by exact name.
- #1572 had already made tools/measure-worker-busy write router sub-causes "p0-standby/none-startable" and "p0-standby/in-review" (tick_label).
- Planner draft dl-54a0cf4d (#4571, part of #1728) found the mismatch: a 44% busy fleet idle on p0-standby/none-startable raised no fleet-busy signal.

## Cause chain (5 whys)
1. Why no fleet-busy signal? The top cause "p0-standby/none-startable" is not in IDLE_CAUSES.
2. Why not? fleet() compared the whole name with `in IDLE_CAUSES`.
3. Why whole names? The watch was written from the router's state names, not from the writer's real output.
4. Why did that not show? The test used made-up cause names ("p0-standby", "none-startable") that the writer never makes for p0-standby rows.
5. Why was the contract unchecked? No test tied the reader's names to the writer (tools/measure-worker-busy tick_label).

## Why tests missed it
tests/test_p0_support.sh fed hand-made caches whose names matched the reader by construction; it never used writer output.

## Why nobody noticed sooner (missing alarm?)
A silent watch looks the same as a calm one: no signal is the normal output, so a miss raises nothing.

## Fix
modules/claude/continuous-work/p0-support.py matches the state part (text before the first "/"), so every p0-standby sub-cause counts and a bare none-startable still counts. --facts appends one line per run to STATE_DIR/p0-support.log (time, fleet %, top cause, signals) so a silent watch can be read back. Not chosen: adding the two slash names to IDLE_CAUSES (the next sub-cause breaks it again).

## Prevention
The test now reads a sanitized sample of measure-worker-busy --json --causes output (tests/fleet-busy-cache.sample.json) and a drift case loads tools/measure-worker-busy and fails when tick_label no longer makes the sample's p0-standby sub-cause names. Mutation: the exact-name match put back fails cases 2, 2a and 3.
