# Lesson: make the test runner give each suite a fresh TMPDIR and fail if it is not empty after (#1097)

About 470 `/tmp/tmp.*` dirs a day piled up from worker test runs. Nobody saw them: the tests passed. Two causes: Python `tempfile.mkdtemp()` with no cleanup (it does not delete itself, unlike `TemporaryDirectory`), and a leak only a run can show. A grep for "mktemp without trap" finds only the first kind.

Fix: tools/run-local-tests sets TMPDIR to an empty dir per suite and FAILs the suite, naming the leftovers, if anything remains. The runner deletes that dir, so /tmp stays clean even when a test leaks. Python tests use `atexit.register(shutil.rmtree, d, True)`.

Pattern: when a rule is "tests must clean up", enforce it where all tests pass through (the runner), not by review.

Gotcha: do not put the new TMPDIR inside the suite's HOME; a test checks HOME is empty.

Check: `tests/test_run_local_tests.sh` T45-T47.
