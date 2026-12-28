# Lesson: a router rule that frees a worker must also free its held work, checked before the new-card loop (#3764)
Topics: workers testing

The #3655 borrow let a p0-standby worker start a new card after 15 min, but its own red PR stayed held until P0 ended. A fix only in the fix path was not enough: assign() tries new cards before it retries held fixes, so the worker borrowed first. The held fix must be retried before the start loop, under the same borrow_ok gate.
