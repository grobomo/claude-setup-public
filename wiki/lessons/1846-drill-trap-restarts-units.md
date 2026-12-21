# Lesson: a drill that stops production must restart it from a trap, and be killable (#1846)
Topics: testing shell-and-scripts

The restore drill stops the main host's units on purpose. If the script dies halfway (a Ctrl-C, a failed check, a bug), the host stays down. So the restart is an `EXIT` trap, set up before the stop, and it runs once.

Gotchas found while testing:
- Bash delays a trap until the foreground command ends. A `sleep 60` would delay the restart by a minute. Run the wait as `cmd & wait $!`: `wait` is interrupted by a signal at once.
- Killing a test's background job only works if you hold the real pid. A shell function in `&` is a subshell, so `kill $!` hits the wrapper, not the script. Use `exec` for the last command in the function.
- Make every command a variable (stop, start, restore, clock, sleep). The same script then runs against fakes, with a fake clock, and a slow fake restore proves the "missed target" exit.

Check: `bash tests/live/restore-drill-dry-run.sh` (case 3 kills the drill and asserts the units were started). Remove the `trap` line and it fails.
