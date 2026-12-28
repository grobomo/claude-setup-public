# Lesson: after an unattended agent run, check the live tree is still on main and clean, and refuse "fixed" if not (#3676)
Topics: pain testing

A brief that says "work in a worktree" is a request, not a guard. diagnose.process now reads `git rev-parse --abbrev-ref HEAD` and `git status --porcelain` in the live tree after the run; off main or dirty means no close, and the escalation names the branch. It never switches back: that could drop the run's work, so a human decides.
