# 0276: RCA gate restored in delegate and grade-worker-pr (#4005)
<!-- Index: 0276: RCA gate restored in delegate and grade-worker-pr -->
Topics: workers testing

Status: accepted 2026-12-29 (card #4005, part of #1728).
Supersedes: the enforcement part of [0038](0038-rca-for-bug-fixes.md)
(0038 stays as written; its rule text is reused).
Undo: revert the PR.

## Context
0038 enforced "every bug fix needs a root cause analysis" in
tools/ship only. [0056](0056-retire-tools-ship.md) retired
tools/ship, so nothing checks it (grep -c -i rca on main gave 0
for tools/delegate and tools/grade-worker-pr, 2026-12-29).

## Choice
Same rule as 0038: text matching `\b(fix|fixes|fixed|bug|bugfix)\b`
(any case) needs `RCA: wiki/rca/NNNN-name.md` (existing file) or
`RCA: none WHY` (3+ words).
- tools/delegate refuses such TEXT without it: exit 2, one line,
  no row filed. The file must exist in the checkout.
- tools/grade-worker-pr adds an "rca" check on the PR title; the
  body needs the line. The page may be on main or in the PR files.
  Only PR mode (number) knows the title; preflight has none.

## Left out, and why
- Titles starting "Review follow-up:": a small change to a PR that
  already passed this check.
- gsu-steps retire PRs: they delete a mechanism, and "fix" in the
  title names old paths, not a defect.

## Tests
tests/test_delegate_rca_gate.sh, tests/test_grade_worker_pr_rca.sh;
a mutant with each gate removed fails them (tools/run-mutation).
