# Lesson: run hand-merge-pr from the live tree or a detached worktree of origin/main, never from the PR's own worktree (#1191)

hand-merge-pr finds its helpers (board, accept-merged-decisions, secretary) next to its own file. Run from the PR's worktree, the merge deleted that branch, the worktree was cleaned up, and every later step failed with rc 127: merged, but the card stayed out of Verify (PR 993). From `git worktree add --detach DIR origin/main` it ran clean (PRs 986, 989).

Check: after `merged PR N`, the output says `card #C moved to Verify` and rc is 0.
