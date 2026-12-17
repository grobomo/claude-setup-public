# Module tests that no CI workflow runs (#889, #1162)

One file per test, so two PRs never touch the same file. Name: the test path
with "/" turned into "__", plus ".txt" (e.g. `modules__x__tests__test_y.sh.txt`).
Content: the reason, one line. Checked by tests/test_ci_runs_module_tests.sh.
