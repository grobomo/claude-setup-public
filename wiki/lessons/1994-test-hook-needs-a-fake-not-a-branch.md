# Lesson: keep tests off a real side effect with a fake in the test env, not a test-only branch in the tool (#1994)
Topics: testing workers

PR 1751 made `pain()` in tools/worker-alarm return early when `ALARM_NOW` (the test clock) was set and `PAIN_CMD` was not, so the tests never called the real pain hub. That puts test logic in production code: a real caller that sets the test clock silently loses pain events, and no test notices.

The fix (#1994) moves the guard to the tests: tests/worker-alarm-lib.sh exports `PAIN_CMD=/bin/true`, and the two `env -i` calls pass it on by hand (env -i drops every variable). Proof that nothing leaked: run the whole suite with `S` pointing to a copy of the tool whose sibling `pain-raise` is a canary that writes a file; no file means no real call.

- How to apply: when a test must not trigger a real side effect, give the tool a command variable and set it to a fake in the shared test setup. Watch `env -i` and `env -u` calls: they drop the fake.
- Splitting a big test: shellcheck memory grows faster than the file. The 665-line file peaked at 174 MB; five parts of 90-180 lines peak at 26-38 MB each. Check that no helper function is defined in one part and used in another (here `hbq`), and diff the sorted PASS names before and after.
