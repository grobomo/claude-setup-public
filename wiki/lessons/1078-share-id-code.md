# Lesson: two views of one list must call one function for the ids (#1078)

The swipe deck and `approval-queue` each parsed N.steps. To show the same step ids, `approval-queue steps` now calls `gsu_review.parse_steps`; the test compares both outputs.

**Lesson:** compare against the same source ref in the test. The deck reads the worktree, the queue reads origin/main; a test that mixes them fails when the worktree moved on.
