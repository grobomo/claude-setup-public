# Lesson: p0-standby with every Queued P0 card already holding an approved PR means the merge sweep is the bottleneck (#1502)
Topics: workers

Workers sat in p0-standby for 60 min while each Queued p0-of-1420 card already had an approved open PR; the sweep's one refresh slot was held by a non-P0 PR (#1357, #1468).

**Lesson:** before writing more cards, check the sweep order and refresh slot. Check: `tools/measure-worker-busy --causes` shows p0-standby, and `gh pr list` shows a PR for each Queued p0-of-N card. Fix: the sweep visits P0 PRs first (#1502).
