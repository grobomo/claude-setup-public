# 0302: the auto reviewer replaces the manager's review
<!-- Index: 0302 Auto reviewer replaces manager review (#4369) -->

Topics: workers testing
Status: accepted, 2026-12-30 (card #4369). The user: "stop reviewing workers, automate it". Supersedes step 3b-0 (shadow mode) of the route-cards-to-workers plan.

## Context
RCA 0104: most router decisions were waits for the manager's review.

## Options
1. Keep shadow mode; the manager decides.
2. The reviewer decides for unprotected PRs only.
3. The reviewer decides for all worker PRs, protected paths included.

## Choice
3. Decision 0068 stays: the user's root gate is the gsu run, so a root script still needs the user's tap. The reviewer checks the files that gate installs: pinned sha256 equals the file at head, no symlink, no IP or secret shape.

Two limits (manager review, 2026-12-30):
1. PR code never runs in the reviewer's account (it holds the GitHub token and the gsu path): the "pwn request" pattern. The reviewer reads the CI result at head, not a local run. Tested: a PR whose tools/run-local-tests writes a marker leaves none.
2. The reviewer never approves its own change. A PR that changes tools/review-worker-pr, tools/approve-pr, the rubric (wiki/howto/review-worker-prs.md), .github/ or CODEOWNERS keeps needs-main-review. All other protected paths go to the auto reviewer. Tested for each of the five.

Later step: deterministic checks cover only wiki/queue/*.steps files. The other guarded paths (self-merge-pr, hand-merge-pr, hooks, sudo tools) get their own checks in a follow-up card.

Sources:
- https://securitylab.github.com/research/github-actions-preventing-pwn-requests
- https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target

## Why
A protected merge never gives root by itself; the gsu run does. Deterministic checks plus the GitHub CI result at head catch what a manual look caught. PROTECTED_REVIEW=0 restores the old wait.

## Undo
Revert the PR, or set PROTECTED_REVIEW=0.
