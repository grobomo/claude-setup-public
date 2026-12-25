# Lesson: log a run's end from one wrapper around main, keyed on the exit code, so no return path can skip it (#2938)
Topics: shell-and-scripts testing

- run-task has many return paths (bad handoff, hub down, outcome rc). A line per path would miss one. `main()` now calls `run_once()` and writes job.done for exit 0, job.failed otherwise.
- Only a run that reached Popen writes lines: "not started" (exit 2) writes none, so the log never shows a started-less end.
- Level 0 lines are dropped by `tools/master-log`, so job.started goes at level 1 (as the clock does, #2897), job.failed at 2.
- `timeout` exits 124 on a real time-out, not 143; test both (a SIGTERM death is 143).
- Reuse a test harness by instantiating its TestCase (`base.RunTask("test_x").setUp()`), not subclassing: a subclass would run all its tests again.
