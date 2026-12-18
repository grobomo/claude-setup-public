# Module tests that no CI workflow runs (#889, #1162)

One file per test, so two PRs never touch the same file. Name: the test path
with "/" turned into "__", plus ".txt" (e.g. `modules__x__tests__test_y.sh.txt`).
Content: the reason, one line. Checked by tests/test_ci_runs_module_tests.sh.

Covers shell tests (`*.sh`) and Python tests (`test_*.py`). A test that a
workflow names, or that a `tools/local-tests.d/*.conf` command names
(local-tests.yml runs those on PRs), counts as run: do not list it here (#1311).
