# Lesson: a hook that inspects its parent processes behaves differently under a worker (#483)

keep-working-on-stop.py walks up the parent processes and skips itself when the first `claude` ancestor was started with -p (#84). Workers run as `claude -p`, so test_work_hooks.sh, called directly, made every check see "headless" and allow silently: 52 failures for workers, 0 for the manager (interactive). The test now always runs the hook under a fake interactive `claude` parent.

Check: `bash modules/claude/continuous-work/tests/test_work_hooks.sh` gives "passed 147, failed 0" run from a worker and from the manager. Any test of code that reads /proc, env or the parent chain must pin those inputs, not inherit the runner's.
