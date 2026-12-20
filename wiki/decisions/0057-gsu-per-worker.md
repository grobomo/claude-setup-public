# 0057: gsu per worker: one run, one account, one lock
<!-- Index: 0057 gsu per worker: one run, one account, one lock (#291) || proposed -->

Status: proposed 2026-12-14 (card #291; the user reviews it, because gsu is a protected path). Design: [gsu-per-worker](../plans/gsu-per-worker.md). Follows [0052](0052-workers-have-full-control.md) and [0030](0030-gsu-run-only.md).

## Context
gsu serves one account (`PLANUSER`/`USER`). Decision 0052 gives workers their own gsu plans, approved by the user.

## Options
1. One shared plan file that all workers write to. The audit cannot say who asked, and two workers overwrite each other.
2. One gsu tool per worker (copies of the script). Four root-owned copies to keep in step, four locks.
3. One tool, accounts listed in root's config, `grant [ACCOUNT]`, one lock, per-run audit with the account.

## Choice
Option 3. Workers get no sudoers rule (0030: gsu-run steps only), so there is no per-worker sudoers file. A `flock` on one file makes one run at a time. The audit and its copies name the account.

## Why
- The guard stays the user's yes on a plan they read. Only the plan's source and the audit label change.
- Accounts come from `/etc/claude-sudo-window.conf` (root), never from a caller or a plan, so a worker cannot add or impersonate an account.
- No worker sudoers file means no worker window: nothing can grant another account.
- Rejected: option 2 (drift between copies), option 1 (no attribution).
- Open for the user: ACL (workers cannot read each other's runs) versus a shared group (simpler); see the plan's "Open points".
