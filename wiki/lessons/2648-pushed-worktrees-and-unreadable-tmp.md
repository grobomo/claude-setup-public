# Lesson: a pushed worktree is safe to delete early, and rm -rf needs chmod first for unreadable dirs (#2648)
Topics: workers shell-and-scripts

- A worktree whose branch has an upstream and `git rev-list --count @{u}..HEAD` = 0 loses nothing when removed: the work is on the remote. Dirty, unpushed, no-upstream and cwd worktrees keep the longer N-day rule.
- `rm -rf` cannot enter a mode-000 subdir, so a /tmp dir with one stayed forever. `chmod -R u+rwx` first (skip symlinks).
