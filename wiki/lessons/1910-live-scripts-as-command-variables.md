# Lesson: write a manager-run live test as command variables, then dry-run it on fakes (#1910)
Topics: testing shell-and-scripts

A live test that needs sudo, a real host or a 90-minute wait cannot be run by a worker. Make every action (stop, start, count messages, read the memory cap, sleep, clock) a variable run with `eval`, with the real command as the default. A dry run then replaces them with a fake clock and a fake "world" and proves the script passes on a good run and fails on each bad one.

- Test the failure cases, not only the pass: a second start, a forbidden file, a missing handoff, a wrong cap, a channel that never catches up. Mutating a check in the script (`= 1` to `-ge 1`) must fail exactly its own case.
- Helper functions called as `x=$(fn)` run in a subshell: a signal to the script waits for them. Return values through a global instead, and wait on the sleep with `cmd & wait $!` (lesson 1846). The dry run times the kill: the trap must run in seconds, not after the sleep.
- A seeded fault must be checkable by root without opening account files: the check tests that a marker file exists, nothing more.

Check: `bash tests/live/phase2-live-dry-run.sh` (about 20 s).
