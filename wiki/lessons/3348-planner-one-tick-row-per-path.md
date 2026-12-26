# Lesson: wrap a tick so one row is written on every return path (#3348)
Topics: testing

A function with many early `return 0` exits is easy to log wrongly: one forgotten exit means no row. Split it: `tick()` calls `_tick()` inside try/finally and writes the single row from a result dict that `_tick` fills at each exit. A test then runs each path and checks the row list equals the expected results exactly.

**Lesson:** `claude -p --output-format json` prints its error in stdout, with empty stderr and exit 1. Show the stdout tail when stderr is empty, or the failure reads "exit 1: ".
