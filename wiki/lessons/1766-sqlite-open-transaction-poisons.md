# Lesson: wrap every hand-made SQLite BEGIN in try/ROLLBACK, or one failed statement breaks every later call on that connection (#1766)
Topics: testing

The hub's test reset ran `BEGIN IMMEDIATE`, then `DELETE FROM task` before `DELETE FROM lease`. The foreign key from lease to task failed, the exception skipped `COMMIT`, and the shared writer connection stayed inside the open transaction. Every later write then failed with "cannot start a transaction within a transaction": 6 of 20 contract tests went red with a 500, far from the real cause.

- Rule: any code that issues `BEGIN` by hand (with `isolation_level=None`) needs `except BaseException: ROLLBACK; raise`, the same shape as `Store.write`.
- Rule: delete child tables before parents when foreign keys are on.
- Check: log the exception text on a 500 (the hub writes it to stderr); the first distinct message, not the most common one, is the cause.

Source: https://docs.python.org/3/library/sqlite3.html#sqlite3-controlling-transactions
