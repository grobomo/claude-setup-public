# Lesson: a silent long wait makes workers skip the hook; name the bound and ban the bypass (#2007)
Topics: workers hooks

A worker saw "waits up to 600 s" and pushed with --no-verify. Say in the wait line how long it is, that the tests then run, and that bypass is not the answer; log each wait (~/.cache/run-local-tests-waits) so the bound comes from numbers.
