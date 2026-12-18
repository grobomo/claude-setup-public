# Lesson: a leftover core.worktree in .git/config breaks every git command in the clone (#1304)
Topics: workers

A clone had `core.bare=true` plus a `core.worktree` pointing at a deleted `.wt/` dir, so every git command died with "unable to set up work tree using invalid config". Fix inside the clone only: `git config --unset core.worktree; git config core.bare false`. Also: switching branches carried another card's uncommitted files into the new branch; `git stash -u` them before you start so they are not committed.

Check: `git status` prints no "core.bare and core.worktree" warning.
