# Lesson: when code starts writing to a shared log, sandbox the log in every existing test that reaches that code, not only in the new test (#3091)
Topics: testing pain

Adding a master-log line to `verify.check` made `tests/pain/test_responder.py` (its own fixture, not `tests/pain/_stub.py`) write a `good.case.closed` test line into the real log under ~/.local/state. The new test was sandboxed; the old one was not.

- Check: count the target lines in the real log, run the whole suite, count again.
- Fix: set `MASTER_LOG_DIR` to a temp dir at module level or in the shared fixture.
