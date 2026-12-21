# Lesson: a session-start hook must exit 0 whatever fails, and say where its data came from (#1773)
Topics: workers testing

A hook that runs at session start has no one to ask. If it raises, the session may not start, so `session-brief` wraps everything and always exits 0 (a test feeds it a malformed mirror). A fallback source (the mirror) is only safe if the output names it and its age: the reader then knows the data may be stale. A harness scenario that must stop the hub mid-run cannot be a steps file, so `run-scenario` now runs an executable `run` in the scenario dir when there is one.
**Lesson:** when a reader falls back to old data, print the source and age in the output, and test the fallback with the primary source stopped.
