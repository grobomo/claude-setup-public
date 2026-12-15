# Lesson: a guard that runs only locally lets PRs merge past it (#561)

tests/test_no_orphan_tests.sh failed on main for 3 tests, because it ran only in the local test runner (tools/local-tests.d), never in CI. Each PR that added a test without listing it was green in CI and merged.

**Lesson:** a guard against PRs must run in the PR check. Add it to a workflow that triggers on the paths it guards (check-wiki.yml fires on tests/** and tools/**).

Check: add a test file to no list and open a PR; the check-wiki job must go red with "FAIL orphan test".
