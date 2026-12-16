# Lesson: grep for the function name before saying it has no tests (#827)

The card changed `stat_rows()` in the comms-app server. The first run wrote a new unit test file because it believed the function had no tests. It did: SR1-SR5 in modules/comms-app/tests/test_serve_comms_app.sh checked the old one-row-per-stat format. They failed in CI and cost a fix run.

Rule: before changing a function, run `grep -rn FUNCTION_NAME` over the whole repo, tests included. Update the old tests that check the old behaviour. If a new test file replaces some of them, say so in the PR body, so removed checks do not look like weakened checks.

Check: `grep -rn stat_rows modules tests` lists both test files, and both pass.
