# 0261: P0 standby fallback order: P0 card, spare assign-of-N card, borrowed card (#3747)
<!-- Index: 0261 P0 standby fallback order || proposed, amends 0236 and 0254, part of #1728 -->
Topics: board-and-github

Status: proposed 2026-12-28. Amends 0236 (pin one worker to one card) and 0254 (p0-standby borrow). The card asked for number 0259; tools/next-wiki-number gave 0261 (0259 and 0260 are taken).

## Context
Under a P0, an unpinned worker with no startable P0 card sits in p0-standby, and after 15 min may borrow a normal card (0254). Meanwhile a pinned worker (0236) may have several assign-of-N cards Queued that only it may start, one at a time. Those cards are ready, planned P0-adjacent work, and wait behind one busy worker.

## Options
1. Keep assign-of-N cards for the pinned worker only (0236 as is).
2. Let a standby worker take any assign-of-N card: the pinned worker could come back to an empty queue.
3. Let a standby worker take a spare assign-of-N card only while the pinned worker is busy, and leave at least ASSIGN_OVERFLOW_KEEP (default 1) of them Queued.

## Choice
Option 3. Start order for an unpinned worker under P0: (1) a P0 card, (2) an overflow assign-of-N card, (3) a borrowed worker-ok card (0254 rules, plus: no open flag, must carry worker-ok). Overflow never takes a blocked, manager, this-host or flagged card, nor card N itself. Log line: `wN: overflow #M (assign-of-N; pinned worker busy)`. The run is recorded in p0-borrow.json, so p0_pass keeps it like a borrow. The idle reason names held cards as `#M assigned to wN`.

## Why
Lending idle reserved capacity while the owner keeps a reserve is the common pattern in schedulers:
- Volcano capacity plugin: a queue borrows idle resources of other queues, which reclaim them on demand (https://volcano.sh/en/docs/user-guide/how_to_use_capacity_plugin/).
- IBM LSF backfill: reserved slots are lent to other jobs as long as the reserved job is not delayed (https://www.ibm.com/docs/hr/SSWRJV_10.1.0/lsf_admin/backfill.html).
- Counter-example, Cloudera YARN reservations stay locked to one application (https://docs.cloudera.com/runtime/7.3.3/yarn-allocate-resources/topics/yarn-application-reservations.html): safe but idle, like option 1.
The keep count is our "do not delay the owner" rule: the pinned worker always finds its next card.

Stack Exchange: a web search found no thread on this; vendor docs above instead. Reddit (community opinion, not official docs; broker summary, #3032): one r/kubernetes thread fits (https://reddit.com/r/kubernetes/comments/1yc1dtz/how_i_stopped_ml_teams_from_hoarding_gpus_with/). One comment says Kueue cohorts plus preemption let teams share a pool without starving each other; the post says a plain quota is a ceiling, not a share. No comment covers an owner reserve lent out while idle.
- Kueue (official docs, checked) has that exact pattern: ClusterQueue `lendingLimit` caps what others in the cohort may borrow, `borrowingLimit` caps what a queue may borrow(quoted from https://kueue.sigs.k8s.io/docs/concepts/cluster_queue/#flavors-and-resources); `reclaimWithinCohort` preemption takes lent quota back (#preemption section, read as a summary only, not quoted). Our ASSIGN_OVERFLOW_KEEP works like a lending limit. We do not preempt a running borrowed run; the kept card covers the owner instead.

## Undo
Revert the PR, or set ASSIGN_OVERFLOW_KEEP very high (no overflow).
