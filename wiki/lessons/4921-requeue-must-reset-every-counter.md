# Lesson: a requeue must clear every counter and block that remembers the failure (#4921)
Topics: planner

A hand requeue wrote a ledger row but the lane's own fail file and its same-input block still remembered the key, so it failed again at once. Tie each piece of retry state to the ledger row, and test "requeue, then run" end to end. Also: a test key must match the real key shape (dl- plus 8 hex), or the ledger reader drops it.
Check: tests/runner/test_planner_user_lane.py test_requeue_resets_the_fail_count.
