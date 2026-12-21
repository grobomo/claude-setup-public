# Lesson: make the event part of the only write path, not a rule callers follow (#1761)
Topics: testing

Rule "every write logs one event" is kept by `Store.write()`: it opens the transaction, runs the caller's change, adds the event and commits, and rolls back if the caller added an event itself. Callers cannot forget it. **Lesson:** enforce an invariant by shape (one entry point) and test it with a mutation that drops the INSERT. **Gotcha:** `executescript()` commits a pending transaction first, so migrations split statements with `sqlite3.complete_statement` and run inside one `BEGIN IMMEDIATE`.
