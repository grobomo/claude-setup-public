# Measure how long PRs wait to merge (#1564)
<!-- Index: Measure PR merge wait: p50/p95 approve to merge (#1564) -->

`tools/measure-merge-wait` is a read-only report for P0 #1420: how long approved worker PRs wait before the merge. Use it for before/after numbers around merge-speed changes.

```
tools/measure-merge-wait
tools/measure-merge-wait --since 72
tools/measure-merge-wait --json
```

It prints the merged count, merges per hour, the wait (p50, p95, max, minutes; nearest-rank percentiles) and the 5 slowest PRs with their CI run count.

Wait = mergedAt minus the approval time. The approval time is, first found wins: the approve mark `auto-reviews/pr-N-HEAD12.ok` (newest mtime), the newest "Manager: OK" review, then createdAt. The `from` column shows which one was used. A PR with only createdAt has no approval time: that span is its whole life, not a merge wait, so it is left out of the wait stats and the slowest list. It still counts in the printed merged count and in per hour, and the report prints "no approval time: N (skipped)". In `--json`, `merged` leaves it out and `no_approval` holds the count (#4256).

Limits: at most 200 PRs per window. Marks exist only on the server that wrote them, so run it there.
