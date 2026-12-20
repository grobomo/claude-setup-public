# 0119: a Manager OK carries across update-branch when the patch-id is the same (#1334)
<!-- Index: 0119 Carry a Manager OK by patch-id (#1334) -->

Topics: workers

Status: accepted (manager accepts on merge; no new software)

## Context
The guard (guard-protected-merge.py, used by tools/hand-merge-pr) counted a "Manager: OK" review only on the PR head. Every main move needs `gh pr update-branch`, which makes a new head, so the OK was void and the manager re-OK'd by hand. Hand-run merge trains on 2026-12-18 (PRs 1025, 1046) failed 3 tries each with "main moved".

## Options
- (a) Keep: re-OK after every update-branch. Safe, but the manager does the same review again for an unchanged change.
- (b) Carry an OK when the PR's own change is byte-for-byte the same: compare `git patch-id --verbatim` (not --stable, which strips whitespace: a re-indent in Python or YAML would keep the id) of `git diff $(git merge-base C main) C` for the OK'd commit and the head.
- (c) Trust any OK on the same branch. Unsafe: a new push would ride on an old review.

## Choice
(b). Fail closed: any git error, unfetchable commit or different id means no carry (old message). A send-back after the OK still cancels it (#709), measured from the OK's time. The log line "OK carried from O[:7] (same patch-id)" names the OK used. The merge sweep (tools/route-merge-green-prs) now runs tools/hand-merge-pr N for a protected PR instead of only alerting; hand-merge-pr still checks the guard, green CI and that main is not ahead, and the sweep alerts as before when it refuses.

## Why
The reviewed change is the same bytes; only main under it moved. patch-id ignores line numbers and the base, so a clean rebase or merge of main keeps it.

## Limit
A main change in the same file or lines the PR touches changes the diff against the new main, so the patch-id differs and the PR needs a re-review. That is the safe direction. Protected files changed on main are not re-reviewed by this: the CI run on the new head still covers them.
