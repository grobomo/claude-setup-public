# Lesson: retry a failed side-effect on the next tick and alert only after a time window (#3915)
Topics: router

A one-off board failure should not page anyone. Keep a retry row with the first-failure time, retry each tick, alert once when the span passes 30 min, then drop the row. Check for an existing card by exact title first, so a "failed" add that really worked never doubles.
