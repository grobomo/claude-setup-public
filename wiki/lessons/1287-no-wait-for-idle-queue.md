# Lesson: never wait for "no other job running" to start a job (#1287)
Topics: board-and-github testing

On 2026-12-18 the CI-slot fix (PR 1059) sat in a merge train whose start condition was "no other train.sh is running". New trains kept starting, so the condition never became true: the one PR that would speed up all the others was last in line.

- Order by value, not by arrival: a fix to the queue itself goes first.
- To jump a queue, use a real priority (own lock, or put it first in the running train), not a wait-for-idle loop.
Check: `pgrep -af 'train.sh [0-9]'` and the unit's wait condition before assuming a queued job will ever start.
