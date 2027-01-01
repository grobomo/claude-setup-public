# Lesson: a rescue path that only runs when a worker is idle never runs for a busy worker; put it before new work (#4873)
Topics: workers

The router had a rescue for a worker's own orphan send-back PR (#1542), but it ran only when the worker had no P0 card to start. A worker that always had new cards never reached it, so PR 4249 (#4759) waited about 16 h. The fix ran the same rescue before any new card start.

Check: `bash tests/test_route_p0_orphan_standby.sh` shows PASS for F1 and F2.
