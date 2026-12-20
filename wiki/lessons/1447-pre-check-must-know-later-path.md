# Lesson: a pre-check that gates a step must pass for every path the step can lead to (#1447)
Topics: workers board-and-github

The merge train refreshed a PR (update from main) only when `self-merge-pr --dry-run` passed. A protected PR never passes that dry run, because it is merged by an approval, not by self-merge. So approved protected PRs were never refreshed and starved behind main (#1444). The gate tested one later path (self-merge) and blocked the other (approved merge).

Check: a test with an approved protected PR that is behind main expects it to be refreshed.
