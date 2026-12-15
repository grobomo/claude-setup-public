# Lesson: share a parser by importing it, keep a fallback (#484)

When two tools need the same list (the worker roster), import the one parser (`roster()` in the router, loaded with `SourceFileLoader` since the file has no `.py`) instead of copying it. A copy drifts: worker-alarm kept reading `ROUTE_WORKERS` and never saw a roster-only worker.

**Lesson:** an alarm must outlive a broken dependency. Wrap the import in `except Exception`, fall back to the old source, and log one line, so a bad router file cannot silence the alarm.

**Lesson:** test a mutation of a file you copy elsewhere with its siblings copied too. A copy of worker-alarm in a temp dir could not find the router, fell back, and the first mutation looked valid but tested nothing.

Check: `bash tests/test_worker_alarm.sh` (R1-R5).
