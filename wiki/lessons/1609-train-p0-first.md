# Lesson: one shared helper for "is this PR P0" keeps two orderings in step (#1609)
Topics: merge

The serial path (#1502) and the batch train had separate orderings; the train ignored P0. Extract the title match once (is_p0_pr) and call it from both.
