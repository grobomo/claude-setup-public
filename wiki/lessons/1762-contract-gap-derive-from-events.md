# Lesson: when the contract lacks a field, derive it from an existing event before asking for a contract change (#1762)
Topics: testing general

The clock tick needs a deadline's start time, but the hub contract's Deadline has only `due_at`. Instead of a breaking-risk contract PR (a day, per the sub-plan), the tick reads the hub time of the `deadline.created` event. It is additive-free and works on the stub and the real hub. Also: the plan's "reminder at 48 min" cannot be asserted on a 15 min tick; assert the first tick at or after the threshold.

Check: `bash tests/test_clock_tick.sh` (scenario passes, no-key mutation is CAUGHT).
