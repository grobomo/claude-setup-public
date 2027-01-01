# Lesson: a gate that waits for a condition needs a time limit, or the work behind it starves silently (#4810)
Topics: workers testing

The #1728 split waited for a p0-standby worker (#1568). With busy workers for 6 h it never ran and 23 Plans were lost, with only a "wait" log line each tick. When you write "if not X: wait", also write "unless we waited longer than N": store when the work last ran (here `max(started)` of the splits table) and fall back after N. Test the time path with a seeded old row, not only the happy path (tests/test_route_split_starved.sh, RCA 0197).
