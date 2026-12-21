# Lesson: make a one-time import idempotent by looking up a stable key in the target, not by remembering what you sent (#1797)
Topics: ingest hub

The hub stub's Idempotency-Key lives in memory, so it cannot make a re-run safe after a restart. The importer instead lists /tasks and matches payload.board_card, so a second run finds its own work. **Lesson:** key on data stored in the target. Check: re-run and compare the task list (test_second_run_creates_nothing).
