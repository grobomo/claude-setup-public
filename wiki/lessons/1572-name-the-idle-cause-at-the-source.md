# Lesson: when one idle label hides two different fixes, split it where the verdict is made (#1572)
Topics: workers

On 2026-12-19 12 Queued P0 sub-cards all had an open PR, yet the heartbeat and measure-worker-busy only said "p0-standby", so the fix looked like "write cards" when the block was the merge queue. The router already knew (route state review), so it now sets v["sub"] ("in-review" or "none-startable") and the tick row, the alarm text and the --causes report read that field instead of guessing from counts. A guess from letter counts (#1538) is a fallback; the router's own field wins.

Check: tests/test_route_p0_sub.sh, and `tools/measure-worker-busy --causes` shows p0-standby/in-review and p0-standby/none-startable.
