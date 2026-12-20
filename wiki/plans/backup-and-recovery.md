# Plan: backup and disaster recovery
<!-- Index: Backup and disaster recovery -->

Status: building: draft, not built (restic hourly backup, keys, retention, restore runbook, tests all left; user choices pending). Date: 2026-12-05. Why: [decision 0006](../decisions/0006-backup-and-disaster-recovery.md).

## Targets

- **RPO** (most data we can lose): 1 hour. Backups run hourly.
- **RTO** (time to be working again on a new server): 1 hour, following the runbook below.

## What is backed up

| Item | Path | Notes |
|---|---|---|
| Claude rules, settings | `~/.claude/CLAUDE.md`, `~/.claude/settings.json` | |
| Claude memory and chat history | `~/.claude/projects/` | Sensitive: contains everything said in chats |
| Claude app state | `~/.claude.json` | |
| Work state, receptionist chat log | `~/.local/state/claude-setup/` | Sensitive: holds receptionist chats (#80), handoff, queues |
| Project working folders | `~/<project>/` | Includes uncommitted work. Also on GitHub |
| Server inventory | `rpm -qa`, `dnf history`, `/etc` files readable by the user | To compare against the change log |

**Excluded:** `~/.claude/.credentials.json` (Claude login), gh login, SSH private keys.
These are re-created on a new server.

## Layout

```
 live server
   | hourly, encrypted
   | (append-only login)
   v
 VPS 2: rest-server
   --append-only
   | daily copy, still
   | encrypted
   v
 object storage
 (other provider)
```

VPS 2 also serves as the standby: in a disaster, restore onto it or onto a fresh VPS.

## Keys and where they live

| Key | Used for | Stored |
|---|---|---|
| Server key (restic password) | Hourly backups | Server, file mode 600; also password manager |
| **Recovery key** (second restic key) | Restoring after a disaster | **Only** password manager + paper. Never on any server |
| VPS 2 maintenance key | Pruning old snapshots | VPS 2 only; also password manager |
| rest-server login (append-only) | Server -> VPS 2 access | Server; also password manager |
| Object storage credentials | VPS 2 -> storage | VPS 2; also password manager |
| GitHub 2FA recovery codes (user + bot) | Account recovery | Password manager + paper |

Rules:
- Every key exists in **two places off the servers**: a password manager (with emergency
  access set up) and a printed sheet kept somewhere safe at home.
- Separate keys per job, so one can be revoked (`restic key remove`) without re-encrypting.
- Once a year: open both copies and confirm they still work.

## Retention

Keep: 24 hourly, 14 daily, 8 weekly, 12 monthly. Pruned on VPS 2 with its own key.

## Proving it works (tests must be real)

| When | Test | Pass condition |
|---|---|---|
| Every run | Backup exit code; timestamp added to the "Claude status" heartbeat | Dead man's switch alerts if the backup is older than 2 hours |
| Weekly | `restic check --read-data-subset=5%` (actually downloads and verifies 5% of data) | Exit 0 |
| Monthly | Automated restore into a fresh podman container; compare file checksums with the live server | All checksums match |
| Quarterly | Full drill: build a fresh VPS from the runbook, timed | Working again within the 1-hour target |

## Restore runbook (outline)

1. New VPS: create the user (root bootstrap step).
2. Clone the project repo; run the setup script.
3. Install restic; restore the latest snapshot using the **recovery key**.
4. Log in again: `claude` (Claude login), `gh auth login` (as the bot).
5. Re-register the self-hosted GitHub runner.
6. Create a new server key and backup login; remove the old ones (assume the old server's
   keys are compromised).
7. Run the verification checks; post the result to the status issue.
8. Comparison test: also try a restore **without** step 3 and see how far the wiki alone gets.

## Bandwidth budget (this VPS: 500 GB, all traffic, resets monthly)

Confirmed 2026-12-06 by the user with the provider's support: the quota
resets monthly (was listed here as 500 GB/year).

Measured 2026-12-06:
- Backup data: 5.1 MB raw, 0.5 MB compressed (xz via Python; `tar` is not installed).
- Growth: the busiest chat file grew 1.7 MB in about 13 hours of heavy use.
- All traffic since boot (15.8 h, `/proc/net/dev`): 937 MB in, 42 MB out. Mostly one-time
  setup (Claude Code alone is 409 MB on disk).

Estimate for hourly backups: **under 20 GB/year**, under 2 GB/month (under 0.4% of the monthly quota). **UNVERIFIED**: assumes
restic re-uploads only the changed chunks of growing files. Measure after deploying.

Rules to protect the budget:
- Integrity checks and restore tests run **on VPS 2**, never pulling data back to this server.
- VPS 2 -> object storage uses VPS 2's bandwidth, not this server's.
- Each backup logs restic's "Added to the repository" size; the heartbeat shows the
  monthly total; alert at 50% of the monthly quota (250 GB).
- Log total traffic daily (from `/proc/net/dev`), so non-backup traffic is visible too.
- Cache container images for QA; do not re-pull per run.

**Inbound counts.** Provider staff, 2020-07-02: "Bandwidth is total transfer, so both inbound and
outbound are accounted for." Meters "reset every first of the month"; when the allowance is used
up, "the system will automatically suspend the VPS" until upgrade or reset.
([private source 1]: a VPS deals blog,
comments; old and unofficial, confirm in the panel.) The provider's panel notice also says the
meter "will reset on the 1st of every month" ([private source 2]: the provider's panel).

**Provider API:** the panel (ctrl) advertises API support. A third-party exporter reads
bandwidth as `total,used,free,percent` in bytes ([private source 3]: a GitHub project).
Later (user, 2026-12-06: not needed now): poll it daily and show usage in the heartbeat. **UNVERIFIED** for the new panel. The old
panel's client API could also reboot and shut down the VPS
(https://docs.solusvm.com/en/solusvm1/api/client/client-overview/), so treat the API key as a secret.

Answered 2026-12-06 (user, provider support): resets monthly.

## User choices needed

1. Provider for VPS 2 (a different provider from this server's is more independent).
2. Object storage provider (any S3-compatible service).
3. Which password manager you use.
4. OK to enable EPEL (Fedora's add-on package repository) for restic.

## Unverified (check before building)

- restic `forget`/`prune` behaviour against an append-only server (docs point to the
  "append-only mode" section of the `forget` docs; not yet read).
- Object-lock (immutability) support at the chosen storage provider.
- `epel-release` availability in AlmaLinux's repositories.

## Phases
Steps that need the user (VPS 2 and object storage provider, password manager, EPEL OK, keys, the first real run) stay out of this list. These parts work against a local test repository, and their tests skip with a clear line when restic is not installed:
1. (built: #1079, `modules/backup/restic/backup-claude-state.sh`, test `tests/test_backup_claude_state.sh`) `backup-claude-state.sh`: runs restic for the paths in "What is backed up", excludes the credentials, takes the repository and password file from a config file (never from the script), logs "Added to the repository" size. Test: backup, change a file, backup again, restore, compare checksums; a credential file is not in the snapshot.
2. (built: #1086, `modules/backup/restic/maintain-backup-repo.sh`, test `tests/test_maintain_backup_repo.sh`) Retention and check wrapper: `forget` with 24 hourly, 14 daily, 8 weekly, 12 monthly, and the weekly `restic check --read-data-subset=5%`. Test: a repository with many fake snapshots keeps the right ones.
3. (built: #1092, `modules/backup/restic/verify-backup-restore.sh`, test `tests/test_verify_backup_restore.sh`) Monthly restore test: restore the latest snapshot into a fresh podman container and compare checksums with the live files. Test: a changed file makes it fail. As built: a file whose live mtime differs from the restored one was edited after the backup and is counted, not failed; same mtime but different checksum fails; an empty restore fails. The container hashes each file in the tar stream (GNU tar `--to-command`) with a read-only root fs, so the test needs no free disk however large the snapshot (manager review, #749 disk full).
4. (built: #1103, `modules/backup/log-network-traffic.sh`, test `tests/test_log_network_traffic.sh`) Daily traffic log from `/proc/net/dev` with a heartbeat line, alert at 50% of the monthly quota (see "Bandwidth budget"). Test: a fake counter file crossing 250 GB raises the alert.
