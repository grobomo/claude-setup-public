# Lesson: a test must unset env vars the code reads (#769)

install-claude-code.sh switches to `runuser` when `SUDO_USER` is set. The worker server runs under sudo-like env, so `SUDO_USER` leaked into the test and tests 5,6,8,9,10 failed there, while CI (no sudo) passed. Fix: `unset SUDO_USER` in the test; test 13 sets it itself.

Check: `SUDO_USER=bob bash modules/claude/install/tests/test_install_claude_code.sh` must pass. Any test of code that reads env vars (SUDO_USER, HOME, PATH) should pin them, then run it with them set to odd values.

Also: rootless podman in the worker sandbox runs only the FIRST shebang script in a container (later ones: "required file not found"), so stub-based tests cannot run there. Not a test bug.

Check tool (#770): `tools/check-test-env-leaks TEST-FILE...` runs each test clean and with odd values for these vars and lists the ones whose result changes. Run it on a few files at a time (the full set takes hours).
