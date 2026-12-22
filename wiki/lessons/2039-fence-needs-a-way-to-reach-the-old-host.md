# Lesson: an epoch check cannot stop a writer that never hears the new epoch (#2039)
Topics: deploy-and-services security

A fencing token only works where the resource checks it, and only for writers that get the news. A live, cut-off old host keeps taking local writes, so the plan pairs the epoch with a hard stop of that host (console power-off) before promotion, and says so as an honest limit. Gotcha: write the check inside the same transaction as the write, or a write can slip between check and commit.
