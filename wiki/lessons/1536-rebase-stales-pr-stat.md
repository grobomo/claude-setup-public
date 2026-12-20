# Lesson: a rebase makes the PR body's diff stat stale; refresh it in the same step (#1536)
Topics: workers

PR 1057 sat 28 h: each rebase fix run left an old stat, the auto-review failed it, and each round cost hours. Check: `tools/grade-worker-pr --preflight BODYFILE` after every rebase.
