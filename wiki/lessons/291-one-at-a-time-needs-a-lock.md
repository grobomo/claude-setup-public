# Lesson: "one at a time" needs a real lock, and children inherit it (#291)

gsu guarded "one window at a time" with "does the sudoers file exist". A gsu-run-only plan never creates that file, so two runs could overlap, and the design for per-worker runs would have made it likelier. The fix is a `flock -n` on one file for the whole run: the kernel drops it when the process dies, so a crash leaves no stale lock. Gotcha: every child process inherits the lock's file descriptor, so a step that leaves a background process behind keeps the lock after the run. Start children with that descriptor closed (`9>&-`).

Check: a test starts a step that backgrounds `sleep 60`, and the next `grant` must not say "in progress". Break the change by removing `9>&-`: that test must fail.
