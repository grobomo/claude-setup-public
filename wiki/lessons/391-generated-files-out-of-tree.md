# Lesson: generated files must not live in a deployed git tree (#391)

**Lesson:** once a directory is a git clone that a deploy fast-forwards, any timer that writes there makes the tree "dirty" and blocks the deploy. Write generated output outside the clone (state dir or the private wiki). Test it by asserting the unit's output path, and mutate the path back to see the test fail.

**Gotcha:** `git checkout -- file` to undo a mutation also throws away your real uncommitted edit. Commit first, or mutate a copy.
