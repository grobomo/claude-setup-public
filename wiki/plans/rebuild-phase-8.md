# Plan: rebuild Phase 8 (failover: epoch fence and promotion runbook) (#2039)
<!-- Index: Rebuild Phase 8 sub-plan || accepted (0169), epoch fence on hub writes, promotion runbook; part of #1728 -->
Topics: deploy-and-services security

Status: accepted, 2026-12-22 (decision 0169). Built: epoch fence, failover installer and gsu steps file, 80 harness scenarios, exit report ../reports/rebuild-phase-8.md (#1874, #1904, #1950). Partly: X-F6, the real drill, is left. Waiting on: Phase 7's real drill (X6), then the manager.

Sub-plan for Phase 8 of wiki/plans/rebuild-master-plan.md (section 10 lists Phase 8 as later and outside the dates). It builds on wiki/plans/rebuild-phase-1.md (the hub, its contract and backup) and wiki/plans/rebuild-phase-7.md (backup to the VPS, restore, takeback). Part of #1728. Facts about the code below were read on main on 2026-12-22.

## Scope and exit

Phase 7 gives an alert plus a tested restore that a person starts. Phase 8 adds what makes a promotion safe: a fence that stops an old hub, or a client still talking to it, from writing after the VPS took over.

Exit (proposed): with the main host stopped, the VPS alerts within 37 min of the last ping (the master's 35 min, read as in Phase 7), a person promotes the VPS, and the hub takes writes on the VPS within 60 min of the alert, with at most one tick (15 min) of data lost. After that, every write with an old epoch is refused (409), on the VPS and on a returning main host. The proof is harness scenarios (section 4) plus one live drill.

Not in scope: automatic promotion (section 3, a manager choice), a third host, replication tools (section 7), running the runner or workers on the VPS (as in Phase 7, the promoted hub answers reads and takes writes, and nothing dispatches runs until the manager says so).

## Phases

Build in this order (details and files in section 8). Each is one card.

1. Hub fence table and epoch check in the write path (card 1; starts after X6).
2. Hub contract v6 (card 2) and the epoch-authority script (card 4), side by side.
3. Backup carries the epoch (card 3).
4. Promote script and abort (card 5), then takeback bumps the epoch (card 6).
5. Failover harness scenarios (card 7).
6. Install how-to, drill script, exit report (card 8).

## 1. Why a standby needs a fence

Master section 9, "Honest limit": "Phase 7 delivers that alert and a tested restore, not automatic failover: a standby that takes over without a fence could become a second writer. Real failover (an epoch fence on every hub write plus a promotion runbook) is a later phase, Phase 8." Section 6.1 makes the hub the one owner of every fact: tasks, leases, deadlines, events. Two writers means two copies of that truth with the same event ids and different content, and nothing in SQLite stops it: the file is single-writer on one host only.

How it happens (all plausible here):

- The main host is only slow or cut off from the VPS. The deadman alerts at 35 min, a person promotes, then the main host comes back and its clock, runner and clients keep writing.
- A client (a worker, a `claude -p` run) holds the old address and keeps calling the old hub.
- A timer or retry fires on the old host after the promotion (idempotency keys help only within one database).
- A mistyped command starts the hub on both hosts.

Today the protection is human care: `restore-hub` refuses on the main host when its state exists, and `takeback` freezes the VPS first and keeps the old DB (modules/restore/README.md, header of modules/restore/takeback). That works while a person is careful and the VPS never takes writes. It does not cover a stale writer after a promotion. This is the standard fencing problem: a lease or a lock alone does not stop a paused holder, so the resource must reject lower tokens (section 7).

## 2. The epoch fence

An epoch is an integer that only goes up. Each promotion makes a new one. Every write is stamped with the epoch of the hub that took it and is refused if the writer's epoch is lower than the hub's.

### Where the epoch is stored

Two places, because one place cannot fence a host that is down:

1. The authority: a small file `epoch` on the VPS, changed only by a forced-command script `modules/failover/epoch-authority` (planned) with compare-and-set: `bump --from N` succeeds only if the file says N, under `flock`, with `fsync` of file and directory, and prints N+1. It never decreases and a lost or empty file is refused (no guessing: the manager restores it from the newest backup's epoch plus one). Same pattern as `receive-backup` (`command=...,restrict`, decision 0161), so a stolen key can only call this script.
2. The hub's database: a new table `fence` (one row: `epoch`, `role` primary or standby or fenced, `since`) from migration `005-fence.sql`, and a new `epoch` column on `event`. The check runs inside `Store.write` in the same `BEGIN IMMEDIATE` transaction as the write (modules/hub/store.py, rule 1: one write, one event, one transaction), so no write can slip between check and commit. The backup carries the table, so a restored copy knows the epoch it was taken at.

### How a write with an old epoch is refused

- The hub's own writes carry the hub's epoch (from `fence`). If `role` is not `primary`, every write returns 409 `stale_epoch` (also `fenced` role after a demote).
- A client may send `X-Hub-Epoch: N` (a new request header, like `X-Agent-Token`). If N is lower than the hub's epoch: 409 `stale_epoch` with the current epoch in the body, so the client learns and retries. If N is higher than the hub's: the hub has been superseded, so it sets `role=fenced`, appends an event `fence.superseded`, and refuses this and later writes. A hub learns it lost from any client that has seen the new one.
- Clients get the epoch from every response (`X-Hub-Epoch` header) and from `GET /health`, keep it in memory, and send it back. Phase 4's runner already keeps a retry rule on idempotency keys; the epoch rides the same code (my reading of Phase 4: confirm in card 2).
- Backups: the manifest gets `epoch`. `receive-backup` on the VPS refuses a copy whose epoch is lower than the authority's. So a revived old host cannot overwrite the VPS's newer copies.
- Reads are never refused (the user can still look at the old hub as evidence).
- The epoch is optional on the wire at first (a missing header counts as the hub's own epoch, for the first release), then required one release later once all clients send it. The contract version rises 5 -> 6 (additive, per Phase 1's rule).

### What the fence cannot do (honest limit)

A hub that is still running, still cut off from every client that knows the new epoch, still takes writes from its own local clients. The epoch alone cannot stop that, since only a message can carry the news. Two backstops, in order of strength:

- Step 1 of the runbook stops the old hub for real (ssh stop, or the provider's console power-off, which is the one fence that works on a partitioned host; this is "STONITH", shoot the other node in the head, the usual name). The promotion refuses to continue until the old host is confirmed stopped or the manager types a go that says "confirmed off by the console".
- Optional self-fence (off by default, section 9 choice 3): the hub renews a short lease with the authority each tick (`epoch-authority renew`) and refuses writes if it could not renew for `FENCE_LEASE_MIN` minutes (proposed 20, measured with the monotonic clock, not wall time). It bounds the damage of a live partitioned host, at the price that a VPS outage makes the main hub read-only after 20 min. Since the VPS is also a single host, that price is real; hence off by default.

### Contract change (so Phase 1's contract tests can grow)

File `modules/hub/contract/hub-api.json` (version 5 now; contract first, stub first, then the hub, as Phase 1 requires). Each item gets a case in `tests/hub/test_contract.py` that runs on the stub and the hub.

| item | change |
|------|--------|
| header | `X-Hub-Epoch` on all routes (request and response) |
| error | code `stale_epoch`, HTTP 409, fields `epoch` (hub's) and `field: X-Hub-Epoch` |
| type | `Fence`: `epoch` int, `role` enum, `since` int, `lease_ok` bool |
| route | `GET /fence` -> `Fence` (public, like `/health`) |
| route | `POST /fence/promote` `{from_epoch, to_epoch}` -> `Fence` |
| route | `POST /fence/demote` `{to_role}` -> `Fence` |
| route | `POST /fence/renew` (only if self-fence is on) |
| health | `GET /health` gains `epoch` and `role` |
| events | `fence.promoted`, `fence.demoted`, `fence.superseded`; every event row carries `epoch` |
| tokens | `promote` and `demote` need the `operator` or `failover` role token (a new role in the token table; the runner and workers cannot call them) |

Contract rules to test: a stale write is refused and appends no event (rule 1 still holds: no write, no event); promote with the wrong `from_epoch` gives 409; promote twice with the same numbers gives one winner; the fence row and the events survive a kill -9 and a backup/restore (Phase 1's `test_crash_safety.sh` and `test_backup_restore.sh` grow one assertion each).

## 3. Promotion runbook

### Who decides

The manager (a task type `promote`, or a person on a phone, per master section 6, where the manager jobs become task types) decides, on the alert. The deadman alerts and never promotes. Reason: the deadman cannot tell "main is dead" from "main is cut off", and a wrong promotion is the one move that creates the split this phase exists to stop. Automatic promotion is a later choice (section 9, choice 1) and would need the self-fence and a third vote (the Phase 7 third watcher could be it) first.

### Steps (each idempotent, state in `promote.state`, a re-run continues)

Entry: `modules/failover/promote` on the VPS (planned), behind `--go`, like `takeback`. The alert text carries the exact command (as in Phase 7).

1. Check the alert is real: `deadman-check` state says stale for more than 35 min, and the main host does not answer a direct probe (`deadman-ping vps-alive` direction reversed, plus an ssh probe). Print what was checked.
2. Fence the old host, strongest first: try `ssh` stop of hub and clock units on the main host (a forced command `fence-self`, planned, that also sets `role=fenced`); if the host cannot be reached, the manager confirms the provider console power-off (a manager step, section 6). The run waits for that confirmation (`--old-host-off`) and records who gave it.
3. Take the epoch: `epoch-authority bump --from N` gives N+1. From here the VPS holds the highest epoch anywhere.
4. Restore the hub from the newest verified backup: reuse `restore-hub` (Phase 7 step 3), then set `fence` to epoch N+1, role primary (`POST /fence/promote`, one event). Preflight, schema and integrity checks are the Phase 7 ones.
5. Start the clock on the VPS so lapsed deadlines fire once (Phase 2 idempotency keys), as in Phase 7 section 2. Runner and workers stay off.
6. Check: `GET /fence` says epoch N+1 primary; a write with epoch N is refused (the promote script sends one on purpose); last event id is at least the newest backup's; `integrity_check` is ok.
7. Announce: one deadman ping `promoted`, one issue comment on #1728 with the timeline (times per step, no hostnames), and the new address for clients (the VPS socket) in the alert so a person or a task can repoint them.

Exit codes: 0 promoted and checked, 2 no usable backup, 3 old host not confirmed off, 4 epoch bump refused (someone else promoted: stop and report), 5 check failed.

### Roll back

The epoch never goes down, so a rollback is a second promotion, forward:

- Before step 4 finished (VPS hub not yet used): `promote --abort` sets the VPS fence to `fenced` and tells the manager; the main host must adopt epoch N+1 at its next start (it reads `epoch-authority get`), so the old host is not at N and the stale-client rule still works. Nothing is lost: no VPS writes exist.
- After the VPS took writes and the main host is repaired: `takeback` (Phase 7 section 5) with one change: its `resume` step calls `epoch-authority bump` again (N+2) and promotes the main hub, so the VPS copy (now N+1) is the fenced one. The diverged case (main wrote after the shipped id) stays "list, never merge, manager decides". Events with an epoch lower than the surviving one are exactly the list to show.
- If the epoch authority file is damaged: the VPS refuses to bump, the runbook stops with exit 4, and the manager restores it (section 6).

### Recovery budget (targets kept: 35 min alert, 60 min restore)

| part | budget |
|------|--------|
| alert after last ping | 37 min max (Phase 2 and 7) |
| human go from the alert | 10 min |
| fence the old host (ssh or console) | 10 min |
| restore, start, checks | measured by X6; must be at most 30 min |
| announce | 2 min |

The last four add up to 52 min, inside the 60 min that count from the alert. The restore number is Phase 7's X6 result: if X6 shows more than 30 min, this table is wrong and the budget is redone before any Phase 8 card starts (an exit condition for the plan, not a hope). The self-fence lease, if turned on, adds no wait to promotion because it only makes the old host stop earlier.

## 4. Failure cases and scenarios

Each scenario is a directory under `tests/harness/scenarios/` run by `tests/harness/run-scenario NAME` with the fake clock (names only, to be written in the cards of section 8):

| case | scenario name |
|------|---------------|
| old host alive and writing after promotion (stale client) | `failover-stale-client` |
| old hub returns after promotion with old DB | `failover-old-returns` |
| partition: old hub alive, no news of the new epoch | `failover-partition` |
| partition with self-fence on | `failover-self-fence` |
| two promotions at once | `failover-double-promote` |
| promote run killed at each step, re-run | `failover-promote-kill` |
| old host never confirmed off | `failover-no-fence-confirm` |
| epoch file lost or emptied | `failover-epoch-lost` |
| backup from old epoch arrives late | `failover-late-backup` |
| VPS hub dies after promotion | `failover-vps-dies` |
| rollback before and after VPS writes | `failover-rollback` |
| clock jump on the standby | `failover-clock-jump` |
| full path: alert, promote, takeback | `failover-full-cycle` |

Each has an expected result (one winner, no event with a lower epoch after the promotion, old DB kept) and one mutation that must fail it (for example: skip the check in `Store.write`; promote without `--from`; skip the old-host confirmation).

Failure notes:

- Epoch race: two `bump` calls with the same `--from` give one success; the other gets exit 4 (CAS under flock).
- Token source regression: a token source must not go backwards after its own failover (a known trap: a Redis token can regress when a replica is promoted). Ours is one fsynced file on one host, and the hub never invents an epoch, so the risk is a restored old file. The hub refuses to start if its `fence.epoch` is above the authority's, unless the manager passes a flag.
- Time: leases and the self-fence use durations on one monotonic clock, never wall-clock times compared across hosts.
- Half-promoted: step 3 done, step 4 failed: the epoch is spent, which is harmless (numbers may skip). The re-run restores and promotes with the stored N+1.

## 5. Recovery targets

Unchanged from the master plan: alert within 35 min of silence (37 with the 1-min timer), hub back within 60 min of the alert, loss at most one tick (15 min). Phase 8 must not make any of them worse; the budget table in section 3 and scenario `failover-full-cycle` (fake time) check the order and sum, and X-F6 (the live drill) measures wall time. Better than 60 is allowed: nothing here slows the restore, since the fence adds one ssh call and one SQL update.

## 6. Needs the manager

Nothing is done by this PR. These steps need the VPS or a gsu run, and belong to a later card (card 8 below). Each is listed here so the manager sees the full cost. Names and paths are plans; the cards fix them.

1. VPS: the epoch authority. Install the script and the first epoch file, owned by the dedicated VPS user (run on the VPS):

```
R=/opt/claude-setup
S=$R/modules/failover
D=/var/lib/claude-fence
sudo install -d -m 0700 -o fence $D
B=/usr/local/bin
sudo install -m 0755 \
  $S/epoch-authority $B/
echo 1 | sudo -u fence tee $D/epoch
sudo chmod 0600 $D/epoch
```

The first epoch is 1 on the main hub too (a one-time `POST /fence/promote`).

2. VPS: one key per job (decision 0161, pattern c). In the dedicated user's `authorized_keys`, one line per key, each a forced command (long lines wrapped here for the phone; they are single lines in the file):

```
command="/usr/local/bin/
epoch-authority",restrict
ssh-ed25519 AAAA... epoch-main

command="/opt/claude-setup/
modules/failover/promote",
restrict
ssh-ed25519 AAAA... promote-phone
```

3. Main host: a forced command `fence-self` for the VPS to stop the old hub (the key lives on the VPS, so a gsu run on the main host adds one line to its `authorized_keys`, and a unit drop-in lets the dedicated user stop the two units):

```
sudo systemctl edit claude-hub
```

4. Provider console: the manager confirms that power-off of the main host works from the VPS provider's panel or API, and writes the steps (no secrets, no host names) in the how-to. This is the only fence that works on a partitioned host. Test it once on a quiet hour.
5. Secrets: the key pairs, and the epoch file backup copy (offline). Never in a PR.
6. Real drill X-F6 in a window the manager names (before Phase 5's first cut-over it stops nothing the user relies on; after that, a quiet hour). The drill script restarts the main units in a `trap`.

## 7. Community advice and existing projects

Labelled opinion and docs, from web search on 2026-12-22, retried on 2026-12-24. Reddit could not be read by the 2026-12-22 run (blocked), and the router's reader returned no usable summary then, so no Reddit opinion is counted yet. A retry was asked for through the PR for #2886: if its Reddit summary comment arrives, a fix run adds it here with thread links; until then the page counts none. Stack Exchange: the search tool refuses serverfault.com (not reachable by its user agent), and a search limited to dba.stackexchange.com and unix.stackexchange.com returned no result, so no Server Fault or Stack Exchange thread is cited. What the retry did find is vendor and project documentation, listed below as primary.

Official or primary:

- Kleppmann, "How to do distributed locking" (2016): the lock service hands out a token that rises on every grant, storage remembers the highest token it accepted and rejects a lower one (his example: token 34 seen, token 33 refused). A lock or lease without the storage check is not safe, since a paused holder wakes up and writes.
- Litestream docs (litestream.io, VFS write mode guide): the tool detects but does not prevent conflicting writers (no distributed locking), and recommends external coordination, such as Redis or etcd, or one replica path per writer.
- The Fly.io posts on Litestream and LiteFS: failover is hard; LiteFS uses a Consul time-based lease so that only the holder writes.

- Pacemaker docs, "Fencing" (ClusterLabs, via people.redhat.com/~kgaillot/pacemaker/doc/2.1/Pacemaker_Explained/html/fencing.html): fencing is the protection against split brain, where nodes cannot talk but can still run the resource; a two-node pair can race to fence each other, so give one side a delay or add a tie-breaker.
- Red Hat support policy for HA clusters, fencing/STONITH requirements (access.redhat.com/articles/2881341): with fencing disabled, split brain is guaranteed after a network split and can corrupt data.

Community and blog opinion (not official docs):

- Practitioner write-ups agree that a lease alone leaves a gap (a frozen holder expires and then writes), and that the old primary should be stopped before the standby is promoted. One ClickHouse write-up on fencing a Postgres primary says promoting does not stop the old primary, so block it first.
- Another source says a cluster without a working fencing device should not be configured for automatic failover. This supports the manual choice in section 3.
- Token sources need care: a Redis token can regress after a replica takes over, because replication is asynchronous (our single fsynced file avoids that).

Existing projects (rule 7, second search) and rule 6 status. Nothing is installed or run by this plan:

- Litestream (SQLite streaming replication to object storage): continuous replication would cut the 15-min loss window. Against it: no fence of its own (above), a second copy path to vet beside `receive-backup`, new third-party code on the hub's data, and it does not choose a primary. Not adopted now. If a card ever wants it, rule 6 comes first (source, release signing, version pin, what it reads), recorded in a decision.
- LiteFS (Consul lease): needs a FUSE mount and Consul, too heavy for a 2.4 GB host (master section 6.1 says the same of k3s).
- rqlite, dqlite, Pacemaker and Corosync: a cluster stack or a Raft server for a single-writer file with one standby. Too much; not adopted.

## 8. Card list

Each is one PR under about 400 changed lines (wiki/worker-notes.md); a card over it moves its tests to a second PR. Titles start with "#NNN" for the card number.

1. "Hub: fence table and epoch check in the write path". Files: `modules/hub/migrations/005-fence.sql`, `modules/hub/store.py`, `tests/hub/test_fence_store.py`. Done when: a write with role not primary is refused with no event; the check shares the write's transaction; migration applies twice; a mutation that skips the check fails a test.
2. "Hub contract v6: epoch header, fence routes, stale_epoch". Files: `modules/hub/contract/hub-api.json`, `modules/hub/stub/hub-stub.py`, `modules/hub/hub.py`, `modules/hub/routes.py`, `tests/hub/test_contract.py`. Done when: every row of the section 2 table has a case that passes on stub and hub, a higher client epoch fences the hub, and the contract tests of version 5 still pass.
3. "Hub backup carries epoch; receiver refuses old epochs". Files: `modules/hub/backup.py`, `modules/restore/receive-backup`, `modules/restore/ship-backup`, `tests/restore/test_receive_epoch.py`. Done when: the manifest has `epoch`, a lower-epoch copy is refused and old copies stay, and Phase 7's receiver tests pass unchanged.
4. "Failover: epoch-authority script". Files: `modules/failover/epoch-authority`, `modules/failover/README.md`, `tests/failover/test_epoch_authority.py`. Done when: bump is compare-and-set under flock, a lost file is refused, never decreases, an `SSH_ORIGINAL_COMMAND` shell command is refused, and a mutation (skip flock) is caught by a two-process race test.
5. "Failover: promote script and abort". Files: `modules/failover/promote`, `modules/failover/fence-self`, `tests/failover/test_promote.py`. Done when: exit codes 0, 2, 3, 4, 5 each have a test, a kill at each step and a re-run give the same end state, and without `--go` or `--old-host-off` nothing runs.
6. "Takeback bumps the epoch". Files: `modules/restore/takeback` (edit), `tests/restore/test_takeback.py`. Done when: resume promotes main with epoch N+2, the VPS copy is fenced, and Phase 7's takeback tests pass unchanged.
7. "Harness: failover scenarios". Files: `tests/harness/scenarios/failover-*/` (names in section 4), `tests/harness/README.md`. Done when: all scenarios pass, each with its mutation failing. Split in two cards (stale and partition cases; promote and rollback cases) if over the size limit.
8. "Phase 8: install how-to, drill script, exit report". Files: `wiki/howto/install-failover.md`, `tests/live/failover-drill.sh`, `tests/live/failover-drill-dry-run.sh`. Done when: the how-to holds section 6 with exact commands, the drill passes `shellcheck` and a dry run on the fakes, and an exit report on #1728 lists each scenario run; X-F6 is marked "waiting for the manager" until run.

Order: 1, then 2 and 4 side by side, then 3, 5, 6, then 7, then 8. Card 2 edits the contract, so it runs on one worker (Phase 1 rule). Hub cards come before any worker uses the header; the header is optional for one release.

## 9. Decided (manager, 2026-12-22)

1. Who may promote: the manager only; no automatic promotion.
2. No promotion until the old host is confirmed off by console: yes.
3. Self-fence lease: off.
4. Wait for X6 before card 1: yes.
5. Litestream rule 6 review: not for now.

## Sources

Checked on this machine (2026-12-22): modules/hub/store.py (`Store.write`, one transaction per write), modules/hub/contract/hub-api.json (version 5, error codes, routes), modules/hub/migrations/001-init.sql to 004-task-hold.sql (no fence table yet), modules/restore/README.md and header of modules/restore/takeback, modules/deadman/README.md (35-min rule), tests/harness/scenarios/ (`vps-restore`, `vps-both-down`, `main-takeback` exist; no `failover-*`), `python3 -c 'import sqlite3'` SQLite 3.46.1.

Plans and decisions: wiki/plans/rebuild-master-plan.md (sections 6.1, 9, 10), wiki/plans/rebuild-phase-1.md, wiki/plans/rebuild-phase-7.md, decisions 0159, 0161, 0168.

Docs and opinion (labelled in section 7):

- Kleppmann, fencing tokens: https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html
- Litestream, VFS write mode: https://litestream.io/guides/vfs-write-mode/
- Litestream revamped (Fly.io): https://fly.io/blog/litestream-revamped/
- Introducing LiteFS (Fly.io): https://fly.io/blog/introducing-litefs/
- SQLite backup API: https://www.sqlite.org/backup.html
- OpenSSH sshd (forced command, restrict): https://man.openbsd.org/sshd.8
- Fencing a Postgres primary (ClickHouse blog): https://clickhouse.com/zh/blog/fencing-a-postgres-primary-that-might-still-be-alive
- Split brain and fencing tokens (codemia): https://codemia.io/archive/split-brain-and-fencing-tokens

Community (Reddit): not read; the router's reader could not fetch it either.
