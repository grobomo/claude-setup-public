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

## Why
A protected merge never gives root by itself; the gsu run does. Deterministic checks plus the kept test run catch what a manual look caught. PROTECTED_REVIEW=0 restores the old wait.

## Undo
Revert the PR, or set PROTECTED_REVIEW=0.
