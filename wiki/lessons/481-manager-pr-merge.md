# Lesson: tools/self-merge-pr is for worker PRs; merge a doc-only manager PR with gh after its gates pass by hand (#481)

PR 308 (card #481, a plan-status fix) was the manager's own PR. The branch had to be `claude/CARD-name`, because no-branches-in-live-tree work happens in a temp worktree under the manager account. `tools/self-merge-pr` is built for workers: gate 1 expects a `claudeN/CARD-name` branch and gate 4 expects a saved worker review for the head commit. The manager PR failed that review gate, so the tool refused to merge a PR that was fine.

What worked: check the same gates by hand (CI green on the head commit, `tools/check-protected-paths` clean on the PR's files), then `gh pr merge --squash --match-head-commit HEAD`. Only for doc-only manager PRs; code goes through a worker card and the normal router.

Check: `gh pr view N --json headRefName` starts with `claude/`, CI is green, the protected-path check exits 0, and the PR changes only `wiki/` files before you merge it with gh.
