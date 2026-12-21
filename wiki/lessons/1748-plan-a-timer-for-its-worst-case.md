# Lesson: a "within N min" alert needs the check interval inside N (#1748)
<!-- Index: Lesson: check interval vs alert deadline (#1748) || deadman timing -->
Topics: wiki-and-docs testing

A deadman that alerts "after 35 min of silence" but is checked every 5 min can alert at 40. Reviewing the Phase 2 sub-plan found this: the exit test advanced 34 then 36 min, which hid the gap. Rule: worst case = limit + check interval, so pick the interval small enough (1 min), and write the test to step the clock in interval-sized steps and assert the minute of the alert.
