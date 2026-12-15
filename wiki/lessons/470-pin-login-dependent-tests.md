# Lesson: a test whose path depends on the login name must pin it, and a check on a missing file must not pass by accident (#470)

While adding remote-worker tests to `tests/test_stop_all_claude.sh`, a new check ran `stop-all-claude --only claude2`. It took the manager path, not the worker path: the manager's name defaults to the login name (`getpass.getuser()`), and the test ran as claude2. The same test run by claude3 or in CI would take the other path. Fix: set `MANAGER_NAME=boss` on that call, as the older O-checks do.

The first version of the same check also "passed" while testing nothing: it read `stop-all.status`, but `--only` writes `STOP-ONE/NAME.status`. The read failed, printed nothing, and "nothing" was what the check expected. Fix: assert on the file the path really writes (and on the exit code), so a missing file fails.

Check: grep the test for anything that reads `id`, `whoami`, `getuser` or `$USER` defaults and pin it; for every "is empty" check, make sure the file it reads exists in that case.
