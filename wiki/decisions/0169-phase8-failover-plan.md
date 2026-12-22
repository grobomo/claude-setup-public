# 0169: Phase 8 failover plan: epoch fence, manual promotion, no replication tool (#2039)
<!-- Index: 0169 Phase 8 failover plan choices || accepted -->
Topics: deploy-and-services security

Status: accepted, 2026-12-22 (the manager, on PR 1792). Part of #1728. Nothing is built. Change it only with a new record that supersedes this one.

## Context
wiki/plans/rebuild-phase-8.md plans failover after Phase 7's restore drill: how a standby takes over without a second writer.

## Options
- Fence: A. epoch on every write plus a stop of the old host (plan section 2). B. stop the old host only (no software check). C. A plus a self-fence lease.
- Who promotes: a person or the manager; or the deadman automatically.
- Replication: keep per-tick backups, or add Litestream.

## Choice (accepted)
- A, with C as an optional switch, off by default.
- A person or the manager promotes; the deadman only alerts.
- Keep per-tick backups; no Litestream now.

Manager decisions on the open choices (plan section 9): 1 only the manager promotes, no automatic promotion; 2 no promotion until the old host is confirmed off by console; 3 self-fence lease off; 4 wait for X6 before card 1; 5 no Litestream review for now.

## Why
- B leaves a returning old host or a stale client free to write; A refuses them in the write transaction.
- Automatic promotion cannot tell dead from cut off, and a wrong promotion makes the split this phase prevents.
- Litestream detects but does not prevent conflicting writers (its VFS guide), so it adds a copy path without a fence.
- Community opinion (labelled): write-ups say stop the old primary before promoting, and no automatic failover without a working fence. Reddit could not be read.
