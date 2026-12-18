# Lesson: wait for the thing a check reads, not for a fixed sleep (#1383)
Topics: testing shell-and-scripts

`test_wake_idle_claude.sh` ran the script, did `sleep 1`, then read the tmux pane for the typed text. The text only shows once the pane's `cat` is scheduled, so on a loaded machine (the pre-push run of the full suite) the read came first and the check failed, though it passed alone. `test_start_claude_work.sh` had the same shape: a second watchdog tick right after STARTED can run before the stub has taken the lock.

- Poll for the exact condition (`typedw TEXT`, `waitfor held`) with a 15 s bound; keep a short sleep only before a "nothing happened" check, where being early cannot fail.
- A helper that wraps another `eval`-ing helper must not pass `$1` inside the quoted condition: it expands in the inner function (my first `typedw` always waited the full 15 s, then passed on a final re-check). Time the suite after adding polls.
- Check: run the test with busy loops on the CPU (`while :; do :; done` x4) 20 times.
