# Lesson: a projection stays idempotent by reading and diffing before every write (#1829)
Topics: board-and-github

Idempotence is not a "done" memory; it is the diff. Read the target, compute the difference, write only that. Replays then write nothing for free, and a failed write needs no bookkeeping: the diff is still there next pass.
