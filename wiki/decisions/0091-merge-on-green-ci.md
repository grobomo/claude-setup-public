# 0091: Worker PRs merge on green CI
<!-- Index: 0091: Worker PRs merge on green CI (#948) || accepted -->

Status: accepted (2026-12-16, card #948)

## Context

Workers sat idle while their PRs waited for the model review (auto-review) or for the manager. The user (#742): "PRs should be merged automatically if all tests pass" and "Let workers work, stop getting in their way".

## Options

1. Keep the model review as a merge gate (status quo).
2. Merge on green CI and no protected path; the review runs but only advises.
3. Drop the review entirely.

## Choice

Option 2. `tools/self-merge-pr` skips gate 4 (self-review) by default, and `tools/route-merge-green-prs` no longer holds a PR for an auto-review "changes" comment. Still blocking:

- red or missing CI;
- any protected path (those still need a manager review and `tools/hand-merge-pr`);
- a send-back the manager wrote by hand;
- `--manager-pr` (own PRs) still needs the saved .ok.

`REVIEW_GATE=block` restores the old behaviour (used by the old test cases and as a rollback switch).

## Why

- CI already runs the tests, grade and mutation checks; the review mostly found body wording and doc nits.
- A worker blocked on review is the most expensive state.
- Findings are not lost: they stay as PR comments and become a follow-up card.

## Risks

A real bug that only the review would catch can reach main. Mitigation: protected paths stay gated, main is deployed by deploy-main with its own checks, and a bad merge is reverted.
