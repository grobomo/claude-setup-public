# Lesson: a priority lane must take the same lock as the normal lane (#1342)
Topics: shell-and-scripts

On 2026-12-18 the manager ran about 20 merge-train units. Each one took `train.lock`, so only one PR was updated and merged at a time. To push PR 1059 to the front, a copy of the script was started from a second folder (a "jump lane"). The script names its lock after its own folder, so the copy took a second lock file. It did not go first. It ran beside the other trains, and each time they merged a PR, 1059 failed with "main moved". That happened twice in 40 minutes.

The fix was one queue: stop every train unit, then start one unit with the PRs listed in priority order (merge-queue, PR list in `queue.list`).

- A lane that should go first has to wait on the same lock as everyone else, or it is just one more racer.
- `flock` is not first-come, first-served: when the lock frees, any waiter may get it. If order matters, use one ordered list, not many waiters.
- Before stopping a unit, check what its child process is doing (`pgrep -P PID -a`). A `gh pr checks --watch` is safe to stop. A merge in a worktree is not.
Check: `pgrep -fa 'train.sh [0-9]'` shows one train process, plus any that knowingly share its lock.
