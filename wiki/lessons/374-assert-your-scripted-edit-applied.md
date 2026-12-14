# Lesson: assert that a scripted edit really changed the file (#374)

I patched a test with a python replace. I asserted the old text existed, but never checked that the replace ran, so the old test line stayed. The suite then failed with a confusing result. Also: a new log line printed to stdout is in the test's OUT, not in LOG (the fake-action log).

Check: after a scripted edit, run `git diff` and read it before running tests.
