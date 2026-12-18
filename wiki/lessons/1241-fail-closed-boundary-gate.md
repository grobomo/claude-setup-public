# Lesson: a root gate must take its test hooks as shell variables, never from the environment (#1241)

- gsu runs as root, so any env var it reads (a path, an extra flag) is something a caller might set. The gsu-totp test hooks (`TOTP_ARGS_*`) are plain shell variables set only by the test after it sources the marked block; production never reads them.
- Test root-only code without root: cut the block out by its begin/end markers (as the pager test does), and pass temp paths as function arguments.
- A checker that scans plan lines must match only step lines (`$ sudo`, `$ gsu-run`, ...), or a note that merely mentions "sudoers" blocks the plan.
- Mutations: run-mutation runs the test by its path in the real tree for SRC defaults; for a test that takes the script as an argument, mutate a temp copy and pass it.
