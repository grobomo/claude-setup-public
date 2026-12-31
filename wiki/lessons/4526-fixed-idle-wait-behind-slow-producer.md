# Lesson: a fallback with a fixed idle wait behind a slow producer keeps the worker idle (#4526)
Topics: workers testing

The assign-step fallback waited 10 min so the planner could supply a card first, but the planner takes 13 to 18 min, so the wait was pure idle time, and it restarted after every step because the step broke the "assigned" streak. Fix: chain on success (skip the wait after 'done'), keep the hold after 'stuck'. Test the transitions (done, waiting, fresh), not only the first start.

Check: `bash tests/test_route_assign_step.sh` (C1 to C5).
