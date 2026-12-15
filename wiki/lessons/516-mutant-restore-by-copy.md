# Lesson: restore a mutated file from a copy, not git checkout, when it has unsaved edits (#516)

For a mutation check on the wake script I broke it with `sed`, ran the tests, then restored it with `git checkout -- FILE` (the worker-notes rule). That brought back the last commit, so it also threw away my uncommitted wiring of the new tool; the next grep showed 0 lines with RETARGET. `git checkout` only restores what is committed.

Check: before a mutant, either commit first, or `d=$(mktemp -d); cp FILE "$d/"` and restore with `cp "$d/FILE" FILE`; after the restore, `git diff --stat` still shows your change.
