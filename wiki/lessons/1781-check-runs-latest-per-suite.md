# Lesson: GitHub's check-runs filter=latest is newest per check suite, not per check name, so a gate must keep the newest run per name itself (#1781)
Topics: board-and-github testing

A pull_request workflow that runs on opened, edited and synchronize makes a new check suite per event. On the same head sha, `commits/SHA/check-runs` (and `statusCheckRollup`) then list one `lint` run per suite: the old failure and the new success. GitHub's UI shows only the newest and says CLEAN; a gate that counts every row says red forever.

- Fix: group runs by name, keep the one with the latest `started_at` (REST) or `startedAt` (GraphQL rollup), then judge.
- Commit statuses differ: the combined status is already the latest per context.
- Test both list orders: a filter that "keeps the last row" passes when the newest happens to come last.
