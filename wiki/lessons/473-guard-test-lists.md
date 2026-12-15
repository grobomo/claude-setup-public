# Lesson: a test nobody runs is worth nothing; guard the lists (#473)

14 test files were in no list (local conf or CI), so for weeks nothing ran them. All but one still passed. A test that names every other test, `tests/test_no_orphan_tests.sh`, now fails when a new test file is in none of local-tests.conf, the CI workflow or tools/ci-only-tests.txt.

Check: add a tracked `x/tests/test_x.sh`; the guard must fail and name it.
