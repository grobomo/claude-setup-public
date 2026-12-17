# Lesson: size a refill by the starved count, and stop at the first empty answer (#998)

The router used to ask the filer for one card per run, so 3 starved workers took 3 runs (15 min) to feed. It now calls the one-card filer once per starved worker and stops at the first call that files nothing, so an empty list costs one call, not N. Source: wiki/plans/auto-refill-queue.md phase 4.

**Lesson:** when a tool does one unit per call, loop in the caller with a stop on the first "nothing"; do not change the tool's contract. Test: N workers with plenty due, with 1 due, and with 1 worker.
