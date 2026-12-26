# Lesson: put a "who starts" rule in one function both the live dispatcher and its shadow call (#3337)
Topics: testing workers
<!-- Index: Lesson: one predicate for dispatch and its shadow (#3337) -->

The builder rule (worker-ok, not blocked or manager) lives in `taskcard.builder_skip`; `dispatch.py` and `builds_tick.would_start` both call it, so the shadow list cannot drift from what the dispatcher starts. A test runs both on the same tasks and compares. A skipped card keeps a "reason" fact, so a router start of it shows as "differs", not a silent gap. Source: #3337, #1728.
