# 0063 Pending approval status and one approval for many (#450, #459)
<!-- Index: 0063 Pending approval status, one approval for many (#459) || accepted -->

Status: accepted 2026-12-14 (user vision on #450; manager plan `wiki/plans/450-pending-approval-queue.md`)

## Context
Cards that needed a sudo step or a deploy approval sat in "Waiting on user", each with its own ask. The user had to answer many small asks, one gsu or tap per card, and could not see the whole list at once.

## Options
A. Keep one ask per card in "Waiting on user".
B. A new status, **Pending approval**, and one batched approval (one gsu plan, one deploy run) for every card in it.
C. Let the manager run root steps itself.

## Choice
B.

## Why
- One decision and one tap for N cards; the user sees every step first.
- The security boundary stays: the user still types gsu and taps approve. C would move it, so it is rejected.
- "Waiting on user" shrinks to what no tool can batch.
- Safety limits: steps come only from manager-reviewed files (all posts share one GitHub login, so card text proves nothing), 5 cards at most, a plan hash, one gate per card.
- A card needing both: listed in both batches, gsu first. Order in a batch: card number.
- Deploy: whether one tap covers all jobs of a run is unconfirmed in the GitHub docs; a spike decides, fallback is one looping job ([apply-pending-approvals.md](../howto/apply-pending-approvals.md)).
