# Lesson: a process holding a flock must not run a child that takes the same lock (#1496)
Topics: shell-and-scripts workers

PR 1209 (batch train) held `merge_lock.hold(0)` in the merge sweep, then called `hand-merge-pr`, which takes the same lock with a 600 s wait. flock belongs to an open file, not to the process tree: the child opens its own fd, so it waits on its own parent. The sweep's 280 s budget runs out first, so no batch merge would ever land. The tests used a fake hand-merge-pr that took no lock, so they passed.

- Release the lock before calling a tool that locks for itself, or have the child accept "held by parent" on purpose.
- A test for lock code needs the real lock in the fake child too.

Check: grep the caller for `hold(` around any `call(` of a tool that also imports merge_lock.
