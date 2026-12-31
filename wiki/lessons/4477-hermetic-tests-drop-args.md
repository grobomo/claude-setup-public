# Lesson: a test with the hermetic header ignores its arguments when run by hand, so prove the "fails on the old file" case with RUN_LOCAL_TESTS_SANDBOX=1 (#4477)
Topics: testing

`bash tests/X.sh OLDFILE` re-runs itself through `tools/run-local-tests --test` and drops OLDFILE (tests/lib/hermetic-header.sh says so), so the old page "passed" the new check. Running `RUN_LOCAL_TESTS_SANDBOX=1 bash tests/X.sh OLDFILE` reached the real check and failed as expected.

Check: run the old-file case and look for the FAIL line, not just the exit code of a wrapper.
