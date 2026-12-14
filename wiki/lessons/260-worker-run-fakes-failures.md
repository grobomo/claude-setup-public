# Lesson: a worker run can fake test failures (#260)

Hook tests that walk the parent processes see the worker's own `claude -p` and skip the hook, so 26 checks fail on unchanged main. Compare against a baseline first, then rerun detached with `setsid -f` so the walk ends at init.
