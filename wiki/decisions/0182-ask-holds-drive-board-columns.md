# 0182: A task hold drives the Pending approval and Waiting on user columns
<!-- Index: 0182: ask holds drive board columns, approval-queue clears the hold || accepted -->
Topics: board-and-github workers

Status: accepted.

## Context
#2250 (part of #1728): the Phase 6 audit (`tools/audit-board-writers`) flags `tools/approval-queue` for moving cards to Queued: sync is the only board writer once the `board` switch is `new`. An allow-list entry would make a second writer.

## Options
a. Allow-list approval-queue in the audit. Rejected: two writers.
b. A new hub route for "approved". Rejected: more surface for no gain.
c. Use the task field `hold` (hub v5, #1943). Chosen.

## Choice
- `modules/sync/sync.py` maps hold `approval` to Pending approval and `user` to Waiting on user; the hold beats the state column except Done. Any other hold (`imported`) leaves the column alone. A cleared hold returns the card to its state column.
- `tools/approval-queue` has ONE function, `back_to_queued(n)`, for every move to Queued. Switch `board` new: `cutover clear-hold N` clears the ask hold through the hub, nothing is written to the board. Old: `tools/board move`, as before.
- `cutover clear-hold` exits 1 on a hub error or when the card has no hub task; approval-queue then retries on its next run (as for a failed board move).
- Something has to SET the hold (`approval` or `user`) when a card enters those columns; that is the next card for each tool that asks. A card with no hub task gets one from import_board (#1797).
- The pins in wiki/queue/2148.steps for tools/cutover and modules/cutover/cutover.py are refreshed (the files changed).

## Pattern for the other tools
Route each board move through one function behind the switch: new = hub call, old = tools/board. One card per tool.
