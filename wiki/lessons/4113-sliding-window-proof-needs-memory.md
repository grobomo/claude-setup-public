# Lesson: a proof read from a sliding window (the last 300 commits) must be saved when seen, or the claim comes back once the window moves on (#4113)
Topics: planner

The planner feed dropped a delegate key while a main commit named it. Once that commit was older than the newest 300, the key came back as new work. The fix writes each key when a name check drops it to an append-only file and reads that file on every run. Rule: when a check reads "recent" evidence for a fact that never stops being true, store the result the first time.
