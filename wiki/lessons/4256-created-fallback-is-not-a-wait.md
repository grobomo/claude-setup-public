# Lesson: a fallback timestamp can turn a metric into noise (#4256)
Topics: workers board-and-github
<!-- Index: Lesson 4256: a fallback timestamp is not a wait -->
A wait stat that falls back to createdAt counts a PR's whole life (review, fixes) as "merge wait", so p95 and max were dominated by unapproved PRs. Count such rows apart and keep the stat to real approvals. Check: tests/test_measure_merge_wait.sh.
