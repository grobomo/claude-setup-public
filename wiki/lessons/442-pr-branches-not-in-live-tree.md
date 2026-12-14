# Lesson: make PR branches in a separate worktree, never in the live tree (#442)

The live tree (~/claude-setup) is what services run from, and deploy-main fast-forwards it to main. A PR branch checked out there makes deploy-main merge main into the branch, or alarm every 5 minutes (it now alarms and exits when the tree is not on main). Fix: for a PR branch use `git worktree add ../claude-setup-wt-NAME -b BRANCH origin/main`, work and push there, then `git worktree remove` it. The live tree stays on main.

Check: `git -C ~/claude-setup branch --show-current` prints `main`.
