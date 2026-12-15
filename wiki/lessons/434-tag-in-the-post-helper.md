# Lesson: put a comment tag in the one function that posts, not in each message (#434)

The SSH-login alert wrote its "[claude]" tag at the start of four different message strings. After the rename to "[L4 ssh-login-alert]", a mutation that put "[claude]" back in one of the four still passed the module test, because the test only exercises one of those paths. Moving the tag into `post()`, the single function every path calls, made any posting test cover all four paths: the same mutation there failed test 2.

Rule: when several messages share a prefix, add it at the choke point (the one function that sends), so no path can miss it and one test covers them all. Mutate the copy a test does not reach, not only the one it does.

A second find on the same card: `secretary say ... #N --as X` crashed with NameError because #419 (flags after #N, checked against a `SPEAKERS` list) and #421 (list replaced by the `SPEAKER_RX` pattern) merged cleanly as text but not as code. Main's say test was red. After two PRs touch the same file, run that file's tests on main.

Check: `sh modules/monitoring/ssh-login-alert/tests/test_ssh_login_alert.sh` passes; change `{TAG}` to `[claude]` in `post()` and test 2 fails.
