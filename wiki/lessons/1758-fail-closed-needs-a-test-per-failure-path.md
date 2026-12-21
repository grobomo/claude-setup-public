# Lesson: a fail-closed hook needs one test per way it can crash (#1758)
Topics: security testing

A hook that "blocks on failure" has many failure paths: bad stdin, a missing or invalid policy file, a bad regex or action in one row. Test each, not one. Also test the opposite: an empty table must not open an unknown role (the safe default lives in code, not in data). Prove it with a mutation that opens the unknown-role path; the tests must fail.

Gotcha: load old hooks with importlib by path (dashes in names) and run tests with `python3 -I`, which drops the script dir from sys.path.
