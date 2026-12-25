# Lesson: a missed tick can only be seen by the next tick, so store the wall time next to the counter and compare (#2937)
Topics: deploy-and-services testing
<!-- Index: Lesson: detect missed clock ticks from the next tick (#2937) -->

- A timer that did not fire writes nothing; nobody can log "I did not run". The next tick is the first code that can notice, so `next_tick()` now keeps `STATE_DIR/ticks.ts` and writes one `job.gap` when the last tick is more than 2 x 15 min old.
- A first tick or a bad ts file writes nothing: no baseline is not evidence of a gap.
- Every master-log call stays best effort (inside try/except), so the log can never stop the clock.
- Test the gap by writing an old ts file, not by sleeping or faking time globally.
