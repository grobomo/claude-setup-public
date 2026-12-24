# Lesson: before keeping the newest N, read the hub query's ORDER BY (#2726)
Topics: clock

The hub's GET /messages orders by rowid (oldest first), so the newest N are the last N: use `[-N:]`, not `[:N]`. Pin it in the test with first and last ids.
