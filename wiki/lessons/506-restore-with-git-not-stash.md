# Lesson: restore a mutated file only from a commit, never "git checkout" on uncommitted work (#506)

In a mutation check I ran `git checkout -- FILE` to undo the mutation. My real change to that file was not committed yet, so the checkout threw it away too. A `git stash; git stash pop` in the same loop was worse: with nothing to stash, `pop` took another worker's old stash and conflicted.

Rule: commit the real change first, then mutate, then `git checkout -- FILE`. Never `git stash pop` without checking that `git stash` made a new entry.

Check: `git status --short` is empty after the mutation run, and `git stash list` is unchanged.
