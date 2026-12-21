# Lesson: cut a release from a detached temp worktree, never pull in the live tree (#1460)
Topics: release

A pull in the live tree skips deploy-main's restarts. Use `git worktree add --detach DIR origin/main`, and have the tool check HEAD equals a freshly fetched origin/main.
