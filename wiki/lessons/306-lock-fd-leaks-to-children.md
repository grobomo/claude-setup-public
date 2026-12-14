# Lesson: an open lock fd is inherited by every child, so a stray child keeps the lock (#306)

`cl` opened the lock with `exec 9>LOCK; flock -n 9` and then ran Claude as a child. fd 9 has no close-on-exec, so Claude and every tool process it started inherited it. flock(2) locks belong to the open file description, so the lock lasts until the LAST copy closes. A tool child that outlived Claude (a background `sleep`, a dev server) kept the lock; the watchdog then saw "running" forever. Test: a fake claude that leaves a background child and exits; probe with `flock -n LOCK true`. It failed before the fix.

Fix: `"$CLAUDE_BIN" "$@" 9>&-`. The wrapper holds the lock, children do not. Trade-off: kill -9 of the wrapper now frees the lock while Claude lives (old test 7 said the opposite on purpose). Accepted: cl runs in tmux, and the watchdog also refuses to start next to a lockless Claude of the same user.

Check: `flock -n LOCK true` after the real holder exits must succeed even with orphans alive. Also: the test host had no user systemd, so a check through claude-unattended failed for the wrong reason; probe the lock directly.
