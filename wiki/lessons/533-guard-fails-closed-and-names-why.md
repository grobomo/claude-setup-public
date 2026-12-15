# Lesson: a repair guard must fail closed and say why (#533)

The plan listed a "clean module tree" guard for auto-fix, but it was never built: nobody reads a plan step list against the code. Review found it (PR 339).

Source: [wiki/plans/health-checks.md](../plans/health-checks.md), Phase 1 step 2 ("Clean module tree guard"); PR 339 review. Clean-tree test: `man git-status` (--porcelain: empty output = clean), https://git-scm.com/docs/git-status.

- Fail closed: if `git status` errors, times out or cannot start, do not fix. "Unknown" is not "clean".
- Return the reason as text ("not fixing X: modules/M has local changes"); it goes into the P1 card, so a human sees why nothing was repaired.
- Make the tool injectable (`HEALTH_GIT`) so tests drive clean, dirty, error and missing-binary with a fake script.
- Check: a mutation that disables each refusal makes a test fail (`tools/run-mutation`). One defensive branch (unit in no module) cannot be reached by tests; say so rather than claim full coverage.
