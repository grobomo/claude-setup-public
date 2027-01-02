# How to sort the Pending approval cards
<!-- Index: Pending approval sort: reason per card, one batch steps file || #4648, dl-8e40343f -->

Done for card #4648 (decision 0318, from #4613). Cause: RCA 0143 (a pile of cards waiting on the user). Design: wiki/plans/450-pending-approval-queue.md. No chat ask, no push, no ping (decision 0069).

## The four buckets
1. Needs no root: back to the build flow.
2. Fixed root script in the time-limited sudo grant: still a gsu run, but listed in the batch with no typing.
3. Superseded: close with the newer card.
4. True user: gsu that needs typing, secrets, a login, or a deploy tap.

Rule of thumb: if the card's own N.steps pins a script and has no needs-input line, it is bucket 2. A needs-input line (paste, login) is bucket 4. A card with no steps file and no root need is bucket 1.

## Result (10 cards, 2026-12-31)
Source: the card text the router read (board repo text). I read each card's wiki/queue/N.steps on main.

- #4137, bucket 2: one pinned script install; code is on main (PR 3731).
- #4149, bucket 2: pinned disk-caps script, apply.
- #4083, bucket 2: read-only summary script.
- #4144, bucket 2: pinned updates job; also covers #3998.
- #2148, bucket 2: pinned retire script; run alone, it retires the old system.
- #3703, bucket 4: the user pastes a read-only token; the last run failed on a wrong token type.
- #3646, bucket 4: needs #3703 first (skipped for that reason).
- #3382, bucket 4: the user pastes a Claude login code.
- #1970, bucket 4: the GitHub token is the only secret typed (the VPS target comes from the sysadmin inventory, #4732).
- #3998, bucket 3: superseded by #4144 (same updates, with the fix).

Bucket 1 is empty: every card had a steps file or a step only root can do.

## Steps file
wiki/queue/pending-approval-batch.steps lists the order, why, check and undo per card. It is comments only on purpose: each card keeps its own pinned N.steps, so a pin cannot drift in two places (#2119). Three batches (cap 5 cards): A no typing, B retire alone, C needs the user.

## Follow-ups for the manager (not done here)
- Close #3998 with a pointer to #4144.
- The board then shows only batch C as true user needs; batches A and B are one go each.
- Re-sort when the board changes: redo this table.

## Tool (#4773)
Re-sort with tools/sort-pending-approval: it writes the record p0-support reads and closes bucket 3 cards through board drop. Bucket 2 and 4 cards show as an info line, not a rule break.

p0-support runs tools/sort-pending-approval itself (#4773) when a Pending approval card has no record row or was edited after its sorted_at, so no timer is needed. P0_AUTOSORT=0 turns it off (tests).
