# Lesson: `git checkout -- FILE` cannot undo a mutation of a new, untracked file (#520)

I mutated a check script I had just written (not committed yet) and restored it with `git checkout -- FILE || true`. The checkout failed (nothing tracked to restore), `|| true` hid it, and the mutation stayed in place.

Check: after every mutation, grep the restored line and re-run the tests green. Commit the file first, or back it up in `mktemp -d`, so the restore is real.
