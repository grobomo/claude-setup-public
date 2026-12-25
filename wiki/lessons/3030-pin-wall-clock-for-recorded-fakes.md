# Lesson: a tool that reads the wall clock into a fake's lookup key must be driven in-process with that clock pinned (#3030)
Topics: testing clock

`board_day1.py` takes T0 from `time.gmtime()` and puts it in the catch-up query (`since=T0`). The fake gh answers only recorded argv lines, so a subprocess run asked for a page that could never be recorded and failed. The harness fake clock does not help: it is the hub's clock, not the tool's.

Fix in the scenario `import-board`: import `board_day1` in the driver, replace `now_iso` with a fixed T0, call `main()`, and record that one catch-up page in gh.json.

How to apply: before recording fake answers, grep the tool for `time.`/`now` feeding an argv; pin it, do not widen the fake to match patterns.
