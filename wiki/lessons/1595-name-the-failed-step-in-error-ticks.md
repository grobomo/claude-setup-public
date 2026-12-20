# Lesson: a state label with no cause cannot be fixed; log the failing step (#1595)
Topics: workers testing

Every worker showed "error" ticks about 7 min/h, but the tick row held only the state, so the cause was invisible. The router now writes the failed step names (for example "assign,cards") into the row, and `measure-worker-busy --causes` shows "error/assign". Rule: when a catch-all state is set, record why in the same row, or the next card is another guess.

Check: `sh tests/test_route_worker_ticks.sh`.
