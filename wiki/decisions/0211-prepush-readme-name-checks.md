# 0211: Pre-push also runs the two README name checks
<!-- Index: 0211: pre-push runs README name checks || accepted, supersedes 0178 in part -->
Topics: testing workers ci

Status: accepted. Supersedes 0178 in part: only its list of static checks (shellcheck, orphan tests, test-tool copies) grows by two.

## Context
PRs lost CI rounds on a missing README bullet (#2951, part of #1728): the two README name checks ran only in CI, so a new file without a bullet showed up as a red check after the push.

## Options
a. Leave them to CI (0178 as it was): costs a CI round per miss.
b. Tag them `# local-only`: they would take the shared lock and run only when mapped files changed.
c. Add them to STATIC in tools/run-local-tests: they run on every pre-push, no lock; about 10 s cold and about 1 s for the infra one.

## Choice
c. A README can go stale from any added file, so the check must not depend on a path map. The cost is small. The line "pre-push: N mapped suite(s) left to CI" stays correct: STATIC suites are not counted as left to CI. Test: tests/test_run_local_tests_static_readme.sh.

Undo: revert the PR.
