# 0011 Mark Claude's GitHub comments; never respond to them
<!-- Index: 0011 Mark Claude's GitHub comments; never respond to them -->

Date: 2026-12-06. Status: accepted (user). Resolves the open item in [0010](0010-github-account.md).

## Context

User and Claude both post as `USER`, so the author name cannot tell them apart. Without a
marker, Claude could treat its own comment as an user instruction and answer itself, forever.

## Decision

Every issue, PR, or comment Claude writes:
1. Starts with the visible label `[claude]` (for the user).
2. Ends with the hidden marker `<!-- claude-bot -->` (for code: an HTML comment, invisible on
   GitHub, so the user will not type it by accident).

When Claude reads GitHub (the timer sweep or the runner trigger):
- Skip any comment containing `<!-- claude-bot -->`: it is Claude's own.
- Skip events whose actor is `github-actions[bot]` (caused by our own workflows).
- Act only on the remaining comments by `USER` (the user). Ignore all other authors.
- Loop brake: at most 10 Claude runs per hour; beyond that, pause and post one alert.

## Tests (when the trigger is built)

- A comment with the marker produces no run.
- An user comment produces exactly one run, and Claude's reply does not trigger another.
- Break it on purpose (remove the marker check) and confirm the loop brake stops it.
