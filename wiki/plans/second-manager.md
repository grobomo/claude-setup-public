# Plan: claude2 becomes a second manager, with its own lane (#4698)
<!-- Index: Second manager plan (#4698) || claim with lease per secretary item, lanes file, failover; part of #1728 -->
Topics: workers board-and-github

Status: planned 2026-12-31. Part of #1728. Source: card #4698 (planner draft dl-3676ad31; replaces plan dl-ab91f2ce; user request held out of supply, #4447). Decision: [0330](../decisions/0330-second-manager-claim-and-lanes.md). Reviewed by a fresh subagent 2026-12-31 (10 findings, folded in: risks 10-13, steps 3 and 5). Steps 2-7 are not built; each is a card listed below.

## What the user asked
A second manager is worth it "if it is clear who is doing what". Wanted: a clone of the manager, same hooks and memories if possible. Then: "let me know what could go wrong with that plan". So this page lists the risks first and builds nothing until the claim (step 3) exists.

## Facts (read 2026-12-31)
- The secretary inbox is `secretary.db` in the manager's home (tools/secretary:202). The mode 600 is forced on every open (tools/secretary:354), and WAL mode adds -wal and -shm files (tools/secretary:358). `delegate.jsonl` is in the same state dir (tools/delegate:136). A clone starts with an empty inbox and cannot read the manager's.
- The manager memory files are not in git. The 16 hooks in settings.json come from repo scripts (modules/claude/continuous-work), so hooks clone cleanly; memory does not.
- claude2 is a worker, about 57% busy over 3 h (fleet 49%). Taking it off the worker pool costs about one worker of supply.
- The shared GitHub account hit its GraphQL limit on 2026-12-31; the manager user made 2252 of 2388 calls in one window (dl-415d177e; counts are as stated on the cards, not checkable from the repo: same for the 57%/49% busy, 101 memory files and 16 hooks). A second manager that polls like the first doubles this.
- Not checked: whether claude2 uses the same Claude plan (usage limits would then be shared). A step-2 check, see below.

## What could go wrong (the user's question)
1. **Two managers answer the same flag.** Today nothing stops it: there is no claim. Fix: step 3.
2. **Empty inbox / split state.** A cloned db would fork the truth. Fix: one db, shared, not copied (decision 0330).
10. **Files the design must change (fresh review, 2026-12-31).** The forced 0600 chmod at tools/secretary:354 and the log opened 0600 (tools/secretary:2930) undo group access: make the mode configurable (660) for the db, -wal, -shm and the claims. `delegate.jsonl` falls back to a per-user dir (tools/delegate:75): force one STATE_DIR for both managers. The other files behind state_dir() (routed log, redact log, qa-watch.tsv, P0, images/) either join the shared dir or stay per-user, decided per file in step 2. WAL needs a local disk (no NFS). The db holds issue text: widening it to a group widens who reads it; only the two managers are in the group.
11. **Expiry while acting.** A paused holder can still run a side effect (gh comment, delegate append) after its lease lapsed. Fix: each claim carries an epoch number (fencing token); every write and side effect checks `claims.epoch == mine` just before it runs, and TTL is longer than the longest action (gh calls get a timeout below TTL; a stall releases the claim).
12. **Flapping failover.** One missed renewal must not move the lane. Fix: the manager lease is dead only after 3 missed ticks; claude2 hands back only between items, never in the middle of one; a dead manager's item claims are freed when its lease is dead, not after each full TTL.
13. **Other:** lease times come from one clock (the host, single source); claim table has a schema version and a migration for the existing db; `busy_timeout` set so BEGIN IMMEDIATE waits instead of failing; each manager has its own gh login and config in its own home (step 6); direct GitHub actions (merge, card move) are outside the claim and stay with the lane owner by kind.
3. **Memory drift.** 101 memory files outside git: the clone either has none or a stale copy, and the two managers give different answers. Fix: one git-tracked source both read (step 2). No personal data in tracked files: the memory is scrubbed or split into "rules" (tracked) and "private" (stays out).
4. **GraphQL budget.** Doubles the polling. Fix: dl-415d177e merges first (step 2).
5. **Stale handoffs.** `handoff.md` is in one home. Fix: handoff goes into the shared state dir with an owner and a time; a reader older than 2 h treats it as a hint.
6. **A "fine" watcher hides a dead manager.** A lease that nobody renews must read as dead, not fine (step 5).
7. **Crossed lanes.** Both act on P0 or a direct chat. Fix: lanes file, one owner per kind (step 4); an item of an unlisted kind goes to the manager.
8. **Rights.** claude2 manager needs a GitHub token with more rights than a worker. Never set by a worker: a Pending approval card (step 6, gsu).
9. **Lost worker.** claude2 stops doing worker cards. Accepted: one of the workers; the scale-up logic adds one.

## Design
- **Claim with lease.** A table `claims(item_key PRIMARY KEY, owner, expires_at, state)` in the shared state dir. To act on an item a manager runs `claim ITEM OWNER TTL` in one `BEGIN IMMEDIATE` transaction: insert if free or expired, else refuse. The owner renews while working and releases (state done) when finished. The action (answer, delegate) is taken only by the holder; the answer write checks the lease again (a holder whose lease expired is refused). Default TTL 10 min.
- **Shared state, one host.** A setgid group directory (group of both managers, umask 007) holds secretary.db, delegate.jsonl, handoff.md and the claims. SQLite locks work between two users on one host. Cross host (the standby of cross-host-recovery.md step 5) needs the hub lease instead; out of scope here.
- **Lanes in a config file.** `modules/claude/second-manager/lanes.json`: kind -> owner. Start: claude2 takes the secretary inbox and worker flags; the manager keeps the planner, P0 and direct chats. A kind not listed is the manager's.
- **Failover.** When the manager's lease (one row, renewed each tick) is expired, claude2 also takes the manager lane; when it renews, claude2 hands back at the next item. Shares the lease code of [cross-host-recovery.md](cross-host-recovery.md) step 5.
- **Clone.** A second-claude-user module step installs the same hooks (repo scripts) and reads the memory source of step 2.

## Phases
Each is its own card; this PR is step 1.
1. **Plan and decision record** (this PR). Rule 7 research asked on Reddit and read by a fresh subagent. Done when: this page and record 0330 are merged.
2. **Prerequisites.** dl-415d177e merged; memory and the global CLAUDE.md in one git-tracked source, scrubbed of personal data; check whether claude2 shares the Claude plan. Done when: both managers read the same files and a scan finds no personal data.
3. **Claim with lease** in tools/secretary and tools/delegate. Files: tools/secretary, tools/delegate, tests/. Done when: a test with two callers (two OS users, different umasks) claiming the same 20 items acts on each item once; an expired lease is refused on the answer write and on the side effect (epoch check); a holder killed mid-action frees its item.
4. **Lanes.** Config file and its reader. Done when: a test routes each kind to its owner and an unlisted kind to the manager.
5. **Failover.** Done when: a test expires the manager lease and claude2 takes the lane, then gives it back on renewal between items; one missed tick does not move the lane; an unrenewed lease reads dead, not fine (risk 6).
6. **Token and rights** on a Pending approval card (gsu). Never set by a worker.
7. **Proof.** claude2 manager clears inbox items for 1 day with no double answer (from the claim log); the manager's hand-work count (dl-41487130) drops.

Undo: set lanes.json to "all manager"; the claim layer stays harmless with one caller.

## Community view (opinion, not docs)
Reddit answers (rule 7, read 2026-12-31; opinion, untrusted):
- r/ClaudeCode (manager and deputy on one inbox): nobody describes a true claim with a lease. The common way is to avoid shared state: one owner per item, a separate git worktree per writing agent, a folder lock for writers (readers share; waiters time out and report), explicit-path commits, and a merge-time check. One person says a lease has to be built on top, with an expiry and a record of who holds each item. This matches the design above (claim record with expiry and holder) and risk of a paused holder (epoch check).
- r/sysadmin (two admins, one ticket queue): no answer; the threads were off topic (redundancy and downtime, email continuity, compliance load). The nearest advice is general: each added failure point adds downtime risk, document the risk and get a stated sign-off, and untested backups go unused in real incidents. So the failover test in step 5 must really run, and one lane owner stays the default. No change to the plan.
