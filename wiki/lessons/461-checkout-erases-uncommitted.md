# Lesson: commit before a mutation check; `git checkout -- FILE` restores HEAD and erases uncommitted edits (#461)

For the mutation check I broke `run-secretary.sh` with sed, ran the tests, then restored it with `git checkout -- FILE` (the worker-notes rule). But my real edit was not committed yet, so the restore put back the OLD file: my change was gone, and the next mutation "ran" against code without the feature. It showed only because the sed for mutation 2 applied to nothing (`git diff --quiet` after the sed said no change) and all four new tests failed at once.

Fix: commit the change first, then mutate and restore with `git checkout -- FILE`. Also confirm each mutation applied (`git diff --quiet || echo applied`); a sed that matches nothing makes a "mutation caught" claim meaningless.

Check: `git status --short` is empty before the first mutation; every mutation prints "applied"; after restoring, the full suite passes again.
