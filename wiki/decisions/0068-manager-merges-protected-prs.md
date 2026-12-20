# 0068: The manager merges protected-path PRs; the user's gate is the gsu run
<!-- Index: 0068 Manager merges protected-path PRs; gate is gsu (#450) || accepted -->

Status: accepted (2026-12-15, #450)

## Context
PRs that touch protected paths (tools/approval-queue, tools/secretary, the router, sudo-window, workflows) were left open "for the user" by manager habit. Decision 0053 only requires the main session's review for them. The user asked on #450 for zero "Waiting on user" cards and one gsu run for everything that needs root.

## Options
1. Keep protected PRs waiting for the user. Cards pile up in "Waiting on user"; the user reads code on a phone.
2. The manager reviews and merges them; anything that needs root goes through the approval queue (wiki/queue/N.steps, one hashed plan, one gsu run).

## Choice
Option 2.

## Why
- A merge changes repo files only. Nothing gains root until the user runs gsu, and the batch shows each step and its sha256 pin (tools/approval-queue).
- Secrets and new security boundaries still get a separate ask (for example #249 TOTP, #294 deploy keys).
- Rollback: a revert PR; the approval-queue chain is reverted in reverse order.

Plan: wiki/plans/450-zero-waiting-one-gsu.md
