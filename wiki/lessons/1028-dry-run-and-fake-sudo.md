# Lesson: give a root-needing script a --dry-run, and test it with a fake sudo that fails the test if called (#1028)

A script that installs system packages cannot be run in CI or by a worker. Route every changing command through one helper (`do_cmd`) that prints in dry-run and runs otherwise; then a test can check the exact command list with no root. Put a fake `sudo` first on PATH that logs a line: if that log exists after the test, the dry-run leaked a real call.

Check: change `do_cmd` to always run; the fake-sudo test and several output tests go red (mutation, #1028).
