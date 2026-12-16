# Lesson: a test step that is cheap in CI can starve a small host (#806)

The full-repo shellcheck takes 2 min on a CI runner. On the 2.4 GB server one run swapped for 45 min (21 s CPU, swap full, memory PSI 97%), and the router held new workers as "host-busy". Rules: (1) run what only duplicates CI in CI only, and lint just the changed files locally; (2) every local suite needs a time limit that kills the whole process group, or one stall holds the lock and the host.

Gotcha: kill only the shell and its child keeps the output pipe open, so the runner waits on it anyway. Start the suite in its own session (`start_new_session=True`) and `os.killpg` it.

Check: `RUN_LOCAL_TESTS_SUITE_TIMEOUT=2` with a suite that sleeps ends in 2 s with `FAIL timeout:` (tests T33-T34 in tests/test_run_local_tests.sh).
