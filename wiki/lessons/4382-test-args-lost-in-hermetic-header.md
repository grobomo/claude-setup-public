<!-- Index: Lesson 4382: hermetic header drops test arguments || fixture runs set the sandbox flag -->
# Lesson: the hermetic header drops test arguments, so a fixture run needs RUN_LOCAL_TESTS_SANDBOX=1 (#4382)
Topics: testing

A test run by hand re-runs itself without its arguments (tests/lib/hermetic-header.sh), so a fixture argument was ignored and the test passed on the real files. To pass a fixture, set RUN_LOCAL_TESTS_SANDBOX=1 for that call. Prove a failure test by seeing the FAIL line, not only an exit code.
