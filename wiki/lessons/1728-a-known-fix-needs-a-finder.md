# Lesson: a known fix that lives only in a lesson is found again by hand, after the cost; give it a check that finds the next case (#1728)
Topics: board-and-github testing
<!-- Index: Lesson: a known fix needs a check that finds the next case (#1728) -->

Lesson 489 (2026-12-14) says a file that many PRs append to should become one file per entry. It was applied to two files (decisions 0065, 0176) and one pain list (uncovered.d), but not to the three pain-row tables that every RCA edits. On 2026-12-29, 7 worker rebase runs in 6.3 h only re-added pain rows (wiki/rca/0056-pain-rows-conflict-every-rca-pr.md).

- Pattern: when a lesson names a shape of problem (a hot append file), add a check that lists every place with that shape, not just the one that hurt. Here: files changed by many merged PRs that only add rows at the end.
- Check: count the same conflict file across worker reports (journal "conflict" lines). The same three names in 7 runs is a shared-file problem, not 7 PR problems.
- Gotcha: a script that resolves the conflict for you (keep both sides, fix the commas) hides the cost. Use it as a stopgap, then remove the shared file.
