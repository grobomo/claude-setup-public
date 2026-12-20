# 0108: workers never wait on manager review
<!-- Index: 0108 Workers never wait on manager review -->

Status: accepted, 2026-12-17 (card #1174). Decided by the user (comms #1148).

## Context
The router (#275, #302) stopped giving a worker a new card once it had ROUTE_MAX_OPEN_PRS (default 3) PRs waiting for my review. The user (comms #1148): "There should not be a limit for how many PRs workers can make until you review". This server already set 99 in the wake env, but a fresh install still capped workers at 3, and the PR CAP alarm fired when the cap was hit.

## Options
1. Keep default 3 and raise it on each server.
2. Default no cap: unset or 0 means unlimited; a positive number still caps (escape hatch for a runaway worker).
3. Remove the variable.

## Choice
Option 2. Review speed no longer limits how much workers produce. The PR CAP alarm can only fire when a cap is set, because the router reports the `cap` state for open PRs only then.

## Why
It matches the user's instruction with the smallest change, keeps an escape hatch, and makes a fresh install behave like this server. Supersedes nothing.
