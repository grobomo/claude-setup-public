# RCA: a review row whose stored PR merged held a worker with red open PRs (#4249)
<!-- Index: RCA: review row with merged stored PR starts no fix run || #4249, part of #1728 -->
Topics: wiki-and-docs

## Symptom
A worker on #1199 was held for 3 hours (77 hold rows) as "waiting for my review (PR 3761)", though PR 3761 had merged. Its open PRs 3747 and 3753 were red and sent back by the merge sweep, but no fix run started.

## Cause chain (5 whys)
1. No fix run. Why: the review branch of `tools/route-cards-to-workers` starts a fix only for `mine`, the open PR matching the route row's `pr`.
2. `mine` was None. Why: the stored PR merged, so it is no longer in the open list.
3. Why only "waiting": the branch `elif open_prs` fires when other open PRs exist, and just says waiting. It never looks at them.
4. Why the row kept the merged PR: the row's `pr` is set when the worker opens a PR and was never moved when another PR of the same card took over.
5. Why nothing caught it: tests covered a row whose own PR is red, and a row with no open PR (worker freed), never the mix.

## Fix
- When `mine` is None and the worker has open PRs, the row is repointed to the open PR that needs a fix (fix or changes set), else the lowest-numbered one. The normal fix/wait logic then runs on it, and the hold line names that PR.
- Test: tests/router/test_review_repoint_merged_pr.py (merged stored PR plus two open, one red: a fix run on the red one). Mutation: dropping the repoint fails all three checks.
