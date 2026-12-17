# Lesson: a test that depends on "who am I" must pin that identity itself (#944)

`test_wake_result.py` passed for the manager and failed 12 of 12 for worker claude2. The app treats a row as the manager when its name equals `manager_name()`, which is `$CLAUDE_STATUS_NAME` or the login name. The test used the worker name "claude2", so on the claude2 account every worker case took the manager branch.

- Any test whose code reads the login, `$USER`, `$HOME` or a status-name variable must set that value itself (here `os.environ["CLAUDE_STATUS_NAME"] = "mgr-test"`), and use a fake name that is no real account.
- Prefer setting the input (env var) over monkeypatching the function: the real lookup still runs.

Check: run the test as two different accounts (or with the variable set to each worker name); the result must not change.
