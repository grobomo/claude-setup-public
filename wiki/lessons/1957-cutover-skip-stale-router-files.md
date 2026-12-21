# Lesson: a reader of a retired writer's files must skip them at cutover, not alarm (#1957)
Topics: testing

After a cutover the old writer stops, so its files go stale and every "is it alive?" reader cries wolf. Gate each reader on `cutover.is_new(pair)`.

**Lesson:** in a test with an alarm, the second `run` in one test file is debounced by the first (seen-state in STATE_DIR). A "no alarm" check after a "has alarm" run passes vacuously. Call `reset` between them, and mutate the gate to prove the test can fail (it did not at first).
