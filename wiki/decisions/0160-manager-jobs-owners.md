# 0160: Every manager-session job gets an owner before the session stops (#1830)
<!-- Index: 0160 Manager jobs owners table || no job without an owner or pain route (#1830) -->
Topics: workers

Status: accepted 2026-12-27 (manager, follows #3402: the owners table exists, wiki/howto/manager-jobs-owners.md:1); was proposed, awaits the manager's confirmation on #1728.

## Context
Phase 6 step 5 stops the manager session. Its jobs (reviews, decisions, cards, Plan comments, approvals, sudo plans, freeze list) have no owner outside it (plan rebuild-phase-6, risks).

## Options
A. Stop the session, fix gaps as they hurt. B. List jobs and owners first (chosen). C. Keep the session in a reduced form.

## Choice
B. The table is wiki/howto/manager-jobs-owners.md. Each job has an owner role or a pain-case route, and a test or a named GAP card. Stop is blocked while a GAP card is unmerged. Community opinion was not checked (no Reddit access); the plan's strangler-fig notes apply: retire the old part only after the new is validated.

## Why
A silent job drop (for example the freeze list) shows only when something breaks. A table makes the gaps visible and testable first.
