# Lesson: a lock held by a slow fake can hide a "never runs twice" bug, so let the fake finish before the rerun check (#1931)
Topics: testing shell-and-scripts

A test for "the reviewer starts once per PR head" passed even with the once-guard removed: the first fake reviewer still held its `flock -n`, so the second start exited silently. The test proved the lock, not the guard. Make the fake finish (short sleep, then wait) before the second pass, then mutate the guard and check the test fails. Rule: when two layers both stop a duplicate, test each one alone.
