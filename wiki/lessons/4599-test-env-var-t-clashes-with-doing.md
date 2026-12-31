# Lesson: a test must not export a variable named T: tools/doing uses and exports T (#4599)
Topics: testing shell-and-scripts

While testing tools/doing, the fake board read `$T/issues` from the environment. tools/doing sets `T=$*` (the task text), and because the test had exported T, the child processes saw the task text instead of the temp dir: the fake wrote nowhere and the test failed in a confusing way. Also: a slow board call that is killed after it made the issue but before it made the board item leaves a twin on the next call, so keep the result (the card number) in a state file and never kill the creating call.

Check: tests for a shell tool export only names the tool does not assign (tests/test_doing_sync_timeout.sh uses TD).
