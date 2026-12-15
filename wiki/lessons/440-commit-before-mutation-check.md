# Lesson: commit your change before a mutation check, or `git checkout -- FILE` erases it (#440)

For the mutation check I edited `ask_rules.py` (allow `rn` again), ran the tests, and restored with `git checkout -- FILE`, as worker-notes suggests. But my real change to that file was not committed yet: `git checkout -- FILE` restores the file from the index (the last `git add`), not "the version before my mutation" ([git-checkout docs](https://git-scm.com/docs/git-checkout): "overwrite the contents of the files that match the pathspec ... from the index"). The edit was gone, and the second mutation silently ran against the old code from main, so its result meant nothing. I noticed only because `git status` no longer listed the file.

Fix: `git commit` (or at least `git add`) the change first; then a mutation is the only difference from the index, and `git checkout -- FILE` removes exactly the mutation. Before trusting a mutation result, check `git diff --stat` shows only the mutation.

Check: after the restore, `git status --short` is empty and the tests pass again.
