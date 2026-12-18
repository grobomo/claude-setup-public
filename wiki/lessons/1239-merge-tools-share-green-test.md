# Lesson: every merge path must call the same CI-green test (#1239)

A second merge tool (hand-merge-pr) skipped the sweep's CI check, so a PR merged while a check ran. Import the one green test instead of rewriting it, and give the fake gh a pending, a failed and a skipped case.
