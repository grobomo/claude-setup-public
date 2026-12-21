# restore: VPS backup receiver (Phase 7)
<!-- Index: restore module: receive-backup || Phase 7 step 1a, #1811 -->

`receive-backup` stores hub backups on the VPS. It is an ssh forced command: the key can only hand it a backup (plan `wiki/plans/rebuild-phase-7.md` section 1, step 1a).

## Input

stdin: a gzip tar with exactly two regular files, bare names, same TICK:

- `hub-TICK.db`: the copy made by `modules/hub/backup.py`
- `hub-TICK.json`: the manifest

Manifest keys: `last_event_id`, `sha256`, `size`, `schema_version`, `hub_time`, `commit`. The receiver checks the first three; the rest are for `restore-hub` (step 3). The shipper (step 1b) does not exist yet; this README is its contract.

## What it does

1. Takes a lock, removes temp files of a killed run.
2. Refuses at 80% disk (`RECEIVE_DISK_MAX_PCT`).
3. Reads members as bytes (never extracts), size cap `RECEIVE_MAX_BYTES` (256 MB).
4. Checks size and SHA-256 against the manifest, runs `PRAGMA integrity_check` on the copy here, and compares `MAX(event.id)` with `last_event_id`.
5. Refuses if the target name exists (file or symlink).
6. Renames into place, writes `backup-ok` (clock time) into `DEADMAN_DIR`.
7. Prunes: keeps the newest 8, plus the newest copy of each of the last 7 days. Only after step 6; a refusal never prunes.

Any refusal: exit 1, one stderr line, a `receive-failed REASON` line in `receive.log`, old copies untouched. Success: exit 0 and a `receive-ok` line.

Retention uses only file names (no state file), so a restart changes nothing.

## Files (RECEIVE_DIR, default ~/backups)

    hub-TICK.db  hub-TICK.json
    receive.log  .lock

## Install (manager step, not done here)

authorized_keys line on the VPS, one key per sender:

    command="/opt/claude-setup/
    modules/restore/receive-backup",
    restrict
    ssh-ed25519 AAAA... ship-backup

(one line in the real file.) `restrict` turns off pty, forwarding and agent (https://man.openbsd.org/sshd.8). `SSH_ORIGINAL_COMMAND` is never read.

## Test

    T=tests/restore
    python3 -I $T/test_receive_backup.py

Backup size on the VPS: not measured yet (needs the VPS; step 7).
