# 0189: User-account clock jobs run in a user unit, root jobs stay in the root clock (#2537)
<!-- Index: 0189 User-account clock jobs run in a user unit || accepted, part of #1728 -->
Topics: workers

Status: accepted, 2026-12-23. Part of #1728.

## Context
The root clock (modules/clock/clock.service) runs as root with ProtectSystem=strict and no HOME for the claude account. Folded jobs that need that account (sweep-needs-you, label-issue-types, manager-reminders, queue-ask, finish-deploy-requests) have no gh login and no writable home, so they fail or do nothing.

## Options
1. Root clock with User=: one account for all jobs. It breaks the jobs that need root.
2. Root clock drops to the claude account per job: needs write access to that home under ProtectSystem=strict, which weakens the sandbox.
3. A user unit pair (service + timer) that runs a user-jobs.d with the same jobs.py. Chosen.

## Choice
Jobs that need the claude account run in a user unit, with its own jobs directory (user-jobs.d) read by the same jobs.py. Jobs that need root stay in the root clock, unchanged.

## Why
Each job runs with exactly the rights it needs. The root unit keeps its strict sandbox, and the user unit has the real home and gh login. One job runner means one set of rules and tests.

## Cost
One more keep timer to watch (the user timer must be kept alive like the root one). Two job directories to place jobs in.

## Not changed
No code changes: this records the choice only. Moving the jobs is later work under #1728.
