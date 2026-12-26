# 0231: replies under new: a small tick makes the reply tasks, not ingest
<!-- Index: 0231: replies under new: own tick for reply tasks (#1728) || proposed -->
Topics: phase5 clock

Status: proposed (#1728, card #3302). The manager accepts or supersedes it.

## Context
Under replies new, `tools/secretary` gives comment and issue items (HUB_KINDS, #3222) to no manager. The shadow tick (modules/phase5/shadow_tick.py) runs only while the switch reads shadow, and nothing runs modules/ingest/ingest.py. So after the cutover a user comment would get no hub reply task. The #1728 Plan quotes 17 to 20 describe this gap.

## Options
- (a) A new tick, modules/phase5/replies_new_tick.py, run every 5 min as a clock job. Only under new or retired. Per waiting, due comment or issue item: `live.reply_task` (key reply-ID, as the shadow tick). It also imports the shadow tick's closers for done items. No drafts, no ledger rows.
- (b) Run ingest under new, with its idempotency key changed. Cost: ingest does more (its own item handling), its key would differ from reply-ID, so tasks the shadow made would be made twice; and it is a change to code that is live today.
- (c) Let the shadow tick also run under new. Cost: it drafts (paid model calls) and posts ledger rows, which are comparison tools with no meaning once the old side is gone; it also looks only at items under 24 h and at chat items, so an old issue would still get no task.

## Choice
(a).

## Why
- It is the smallest code that closes the gap and reuses `reply_task` and the shadow closers by import, so the key reply-ID stays the same and a task made in shadow is found again (idempotent, no duplicates).
- No paid calls, no writes to GitHub, the board or the secretary DB (read-only).
- Any age: an issue item two days old still gets its task (the shadow window is 24 h).
- Undo: revert the PR; the switch gate means it does nothing before the cutover.
