# Lesson: measure disagreement with a report-only check before you remove the old source (#1427)
Topics: board-and-github testing

`tools/check-assignment-consistency` compares board Now with routes.db and only counts mismatches (counter file `assignment-mismatch.count`). The gate for removing task lines (S6b) is a day with `bad` unchanged. **Lesson:** ignore young routes (GRACE_S) or the check cries wolf on sync-now lag, and test the grace with a mutation.
