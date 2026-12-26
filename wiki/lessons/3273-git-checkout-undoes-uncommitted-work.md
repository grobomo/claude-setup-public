# Lesson: undo a mutation with a saved copy, not `git checkout FILE`: before the commit, checkout throws away the real change too (#3273)
Topics: testing general

While proving a test catches a mutation, I reverted the mutated job script with `git checkout FILE`. The change was not committed yet, so checkout restored the main-branch version and silently dropped the launcher I had just written. A count check right after (`grep -c` for the new line printed 0) caught it.

Rule: before a mutation, `cp FILE /tmp/x` and restore with `cp /tmp/x FILE`, or commit first; then check the real change is back (rerun the test or grep for the new line).
