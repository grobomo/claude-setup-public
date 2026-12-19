# 0027: a refused auto-review left a PR stuck (#633)
<!-- Index: RCA 0027: refused auto-review left a PR stuck -->

Found: 2026-12-15, PR 410 (card #599), merged by hand.

## Symptom
`review-worker-pr` refused ("empty or too long fix"). The merge sweep
then got rc 2 "no saved review ... (auto-review refused: ...)" from
`self-merge-pr --saved-review` on every tick, logged "next tick" and
did nothing else. Nobody was told. The manager's "Manager: OK" did not
help.

## Cause chain
1. Why stuck? The sweep never starts a review (no model call per tick),
   so a refused head has no review file and none will appear.
2. Why did the manager's OK not help? Since #606 the OK is the file
   written by `tools/approve-pr`, but `gate_saved_review` only looked
   for that file after it had read a `needs-main-review` review. With a
   `.refused` file and no review it stopped at rc 2 before reading it.
3. Why no alert? #690 alerts only when a comment "Manager: OK" exists
   and is not formal. With no such comment, a refused head was silent.

## Fix
- `self-merge-pr`: a refused review (`.refused` exists for the head and
  body) plus a valid `approve-pr` file for the head passes gate 4. All
  other gates (CI, protected paths) still apply. No `.refused` and no
  review: still rc 2.
- `route-merge-green-prs`: a refused head gets ONE secretary alert per
  head ("PR N: auto-review refused ... run tools/approve-pr N"),
  skipped when the OK-comment alert or an approval file already exists.
- Not done, on purpose: accepting a GitHub review "Manager: OK on
  <sha7>" as the saved review. Workers and the manager post as the same
  GitHub login, so that text can be forged (decision of #606). The
  trusted equivalent is `tools/approve-pr`, which is now honoured.
- Tests: tests/test_self_merge_pr.sh, tests/test_route_merge_green_prs.sh;
  mutations of the new approval branch and of the once-per-head check
  are caught.

## Lesson
[633-every-stop-state-needs-an-exit](../lessons/633-every-stop-state-needs-an-exit.md)
