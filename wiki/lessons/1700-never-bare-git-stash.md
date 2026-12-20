# Lesson: a bare `git stash` in a worktree hides your edits in the shared stash; recover by SHA, never pop (#1700)
Topics: git

While testing #1700 a stray `git stash -q` (meant as a no-op) moved the uncommitted change into the stash stack that all worktrees share. Recovery: `git stash list --format='%H %gs'`, `git stash apply SHA`, then drop only that entry, found again by its SHA. Never `git stash pop`: another session may have pushed on top. Better: a temporary WIP commit.
