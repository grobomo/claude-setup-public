# Lesson: in a test, wait for the condition, never a fixed sleep (#790)

tests/test_start_claude_work.sh used `sleep 1` after starting a fake process, killing a pane, or holding a lock, then checked the result. On a loaded runner one second was not enough, so the test failed at random, also on clean main (#783). A fixed sleep is a guess about the slowest machine. The file now has a `waitfor COND [TRIES]` helper that polls every 0.1 s (10 s cap) and returns as soon as the condition is true: fast when idle, patient when loaded. Where there is nothing to poll (a lock held in a subshell), the subshell now writes a ready file.

Check: `grep -n 'sleep [0-9]' tests/*.sh` should show only sleeps that ARE the fake workload (`sleep 600`), not waits before a check. Run the test 20x with 5 copies in parallel to expose timing.
