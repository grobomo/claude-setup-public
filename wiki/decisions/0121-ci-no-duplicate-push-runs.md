# 0121: CI runs once per change; stale runs cancel (#1329)
<!-- Index: 0121 CI runs once per change; stale runs cancel (#1329) -->

Topics: ci

Status: accepted (manager decision; no new software, no boundary change)

## Context
Merges stalled for over an hour on 2026-12-18. GitHub Free gives 20 concurrent jobs for the whole account; extra jobs queue. With 28 open PRs, 39 runs were queued. Two workflows wasted slots: check-wiki ran on both push and pull_request for every worker push (two identical runs), and scan-private-data ran on every push with no cancel, so a superseded push kept its slot.

## Options
- (a) Ask GitHub Support for more slots. Not offered on Free.
- (b) Self-hosted runner. New boundary (code from PRs runs on our host); not for a slot problem.
- (c) Run each check once per change and cancel stale runs. Same pattern test-modules (#256) and take-screenshots (#271) already use.

## Choice
(c):
- check-wiki: push only on main; PRs are covered by pull_request.
- check-wiki and scan-private-data: `concurrency` per workflow and ref, `cancel-in-progress: true`.
- scan-private-data keeps running on every push (a leak can be on any branch). Cancelling an older scan loses nothing, because each scan reads all files and the full history.
- Hand-merge trains run one at a time (ADR 0114). Parallel trains make each other's CI stale ("main moved"), and every retry runs the full matrix again.

## Why
Fewer duplicate jobs leave more of the 20 slots for real PR checks. No gate is removed: `gh pr checks` still sees every PR-event run.

## Sources
- Concurrency and cancel-in-progress: https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency
- Job limits per plan (Free: 20): https://docs.github.com/en/actions/reference/limits
- Reddit (via summarize-reddit-quarantined, r/github and r/devops): no on-topic threads; one r/devops thread recommends path filters to skip unneeded CI jobs (community opinion).
