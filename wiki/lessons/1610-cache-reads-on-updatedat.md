# Lesson: cache per-item API reads on (updatedAt, head) plus a TTL, and test with a call-counting fake (#1610)
Topics: board-and-github testing

route-prs read comments and reviews of every open PR on every run (40% of all gh calls, #1420). The fix keys the result on the PR `updatedAt` and head SHA. A new comment bumps `updatedAt` (seen live on open PRs); a review alone could not be shown to, so the entry also expires after 30 min. Skip the cache when `updatedAt` is under 5 s old (a same-second comment would be missed) and when a read failed.

- A fake `gh` that logs each call makes "0 calls on the second run" a plain assert.
- tools/route-prs embeds Python in a bash single-quoted block: no apostrophe in its comments or docstrings.
