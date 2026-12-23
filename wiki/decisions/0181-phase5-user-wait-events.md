# 0181 Phase 5: msg_in and user waits from secretary.db items (#2254)
<!-- Index: 0181 Phase 5: msg_in and user waits from secretary.db items (#2254) || accepted -->
Topics: workers testing

Status: accepted 2026-12-22.

## Context
The live `phase5-measure --targets` run printed "reply: too few samples (n=0)" and "oldest user item: 1130665 s FAIL" (#2254). msg_in came only from `secretary-routed.log`, which lists just the items handed to a worker (and the log did not exist live). user_wait came from asks and Pending approval cards: the system waiting on the user, so an old unanswered ask failed the target. The manager decided (card #2254) that "oldest waiting user item" (wiki/plans/rebuild-phase-5.md:71) is a user item waiting on the system, as in wiki/plans/rebuild-master-plan.md:211.

## Options
1. Keep the routed log as the msg_in source and fix the log.
2. Derive msg_in and user_wait from every `items` row of a user kind; give asks and approvals their own event type.

## Choice
Option 2. `USER_KINDS` in modules/phase5/events_export.py (issue, comment, edit, chat, sketch; tested) gives msg_in{key=ID} and user_wait{item=iID} at `created`, user_done at `closed_at`. Asks and Pending approval moves now give ask_wait / ask_done, which metrics.py does not count in user_age. The routed log is still read (same key and time give one line).

## Why
Every user message is an items row; only some are routed, so option 1 can never reach n of 20. The kind list is code with a test, so a new user kind is a visible one-line change.
