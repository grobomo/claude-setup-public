# RCA: a card blocked on its own PR sat 98 min (#4705)
<!-- Index: RCA: self-wait block || a card blocked on its own PR; fixed in #4705, part of #1728 -->
Topics: board-and-github workers

Part of #1728, planner draft dl-b9bd6609.

## Symptom
At 15:48 CST #4337 was blocked on "Waits on PR 3905" and #4271 on "Waits on PR 3832", each card's own PR. PR 3905 sat 98 min with the OK.

## Why (5 whys)
1. PR 3905 was not merged: route-merge-green-prs skips the PR of a blocked card.
2. The card was blocked on that PR: the block was used as a hold ("wait for this review").
3. unblock-cards lifts a block only when the ref merges: the PR could not merge, so it never lifted. A deadlock.
4. `board block` (block_refs.block_note) checks only that a ref exists, not whose it is.
5. No sensor counted blocked cards whose only ref is their own PR.

## Why the system allowed it
There is no separate "hold" state, so workers use `blocked`. Sweep and unblock assume the blocker is someone else.

## Fix (decision 0333)
Write-time refusal in `board block`; read-time lift in unblock-cards. Proof signal: 24 h after deploy, no sweep "blocked, skipped" line for a PR's own card.
