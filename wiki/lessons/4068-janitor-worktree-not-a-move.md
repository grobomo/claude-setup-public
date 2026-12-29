# Lesson: a git worktree is removed with git, after a dirty and unpushed check (#4068)
Topics: testing shell-and-scripts

A worktree dir holds a .git pointer that the main repo tracks, so a file move would leave a stale entry. Use `git worktree remove` (no --force), and skip any tree with `status --porcelain --untracked-files=all` output or `rev-list HEAD --not --remotes` output. Test it with a clean, dirty, unpushed and fresh worktree in a temp repo.
