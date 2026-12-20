# Lesson: capture a tick step's output with a wrapper function that step calls, so the log keeps working (#1571)
Topics: workers shell-and-scripts

`step` appends a command's output to the log. To also keep the last run in a file, pass a shell function to `step` (it runs `"$@"`, so functions work): the function writes to a temp file, rotates the old file, writes header plus `tail -n N`, echoes the output on and returns the rc.

Check: tests RL1 to RL4 in tests/test_wake_idle_claude.sh.
