# Lesson: a rule "main moved, so start over" needs a disjointness check, or slow CI never finishes (#1529)
Topics: workers shell-and-scripts

The batch sweep closed its draft on any main move; with main moving faster than CI the batch never landed. Compare old..new main to the batch's files: no shared file means the build is not made stale by the move (decision 0129). Keep the merge gate strict (tree == tested) and only spare the wasted wait.

Check: tests/test_merge_batch_sweep.py (moved + disjoint + pending waits; overlap or unreadable rebuilds).
