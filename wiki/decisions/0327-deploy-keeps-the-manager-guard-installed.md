# 0327: deploy keeps the manager hand-work guard installed
<!-- Index: 0327 Deploy keeps the manager hand-work guard installed (#4682) -->

Topics: workers testing
Status: accepted, 2026-12-31 (card #4682). RCA 0167. Builds on #4380.

## Context
The guard hook was merged but never installed on the manager (RCA 0167), so a hand-written send-back went out.

## Options
1. Mark the installer `# deploy-rerun: run`: deploy runs it once when it changes. Fixes today, but a later edit of settings.json (or a fresh host) drops the hook silently.
2. A drift check that re-adds a missing hook after every deploy. Covers loss at any time, but runs only when a deploy happens.
3. Both.

## Choice
3. The marker brings the hook in on the first deploy (cheap, the existing #1900 path). `tools/ensure-manager-hand-work-guard` is the drift check, deploy-main step 7i. It only counts `deny-manager-hand-work` in settings.json and re-runs the idempotent installer; it needs no new timer. Hooks enforce "deterministic control" (https://code.claude.com/docs/en/hooks-guide), so the hook must be proved live, not just merged.

## Decision 0302 stays working
The guard denies `tools/approve-pr` for the manager, unchanged. PRs that change tools/review-worker-pr, tools/approve-pr, the rubric, .github/ or CODEOWNERS still keep needs-main-review (the auto reviewer never approves its own change). The manager does not approve them by hand: it files `tools/delegate` for a worker who did not write the PR, and the approval waits in Pending approval for the user. A sibling plan replaces this wait; this change does not touch the 0302 gate.

## Why
A drift check is the "system that compares live with wanted" the RCA found missing. It is small and idempotent. Community advice: Reddit asked via broker (see PR); no other source needed for a three-line check.

## Community opinion (Reddit, r/ClaudeAI; not official docs)
Asked how people keep hooks installed and detect drift. No comment covered cross-machine drift directly. Related points: enforce with a real hook, not a setting (commit-msg, shoumikgoswami, score 13); a repo that sets its own `core.hooksPath` silently ignores a global hook, the drift problem in small form (OP, Michael_Jeffords); move checks into code, not model reasoning (Havlir, norviking). This supports a code drift check run by deploy. No change to the design.

## Undo
Revert the PR. `install-manager-hand-work-guard.sh remove` takes the hook out; step 7i would put it back, so revert first.
