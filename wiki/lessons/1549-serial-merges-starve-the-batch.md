# Lesson: a train that must be rebuilt on every new main never lands while serial merges keep moving main (#1549)
Topics: workers general

A batch whose CI takes longer than the gap between serial merges is stale before it finishes: every rebuild ends in "main moved, rebuilding" (#1420: 20+ builds, 0 merges). Keeping the draft when new commits are disjoint (#1529) does not help when the batch and the serial PRs share a hot file. The fix is a short, bounded priority: after 3 rebuilds of the same set the sweep writes `merge-batch/PRIORITY` (PRs, files, since) and only PRs that share a file with the batch wait; it ends at the batch outcome or after 45 min, so it cannot deadlock.

Check: any "hold" file needs an expiry that the reader enforces itself (here `merge_priority.read` removes an old one), not only the writer.
