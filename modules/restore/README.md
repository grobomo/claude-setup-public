# restore: VPS backup receiver (Phase 7)
<!-- Index: restore module: receive-backup, ship-backup || Phase 7 steps 1a, 1b (#1811, #1834) -->

`takeback` and `receive-backup-main` (#1845): after a drill the main host takes the hub back, behind a human `--go`; see the header of `takeback` and plan section 5.

`receive-backup` stores hub backups on the VPS. It is an ssh forced command: the key can only hand it a backup (plan `wiki/plans/rebuild-phase-7.md` section 1, step 1a).

## First steps

Read the receiver header, then run its test:

```
cd modules/restore
sed -n 1,30p receive-backup
cd ../../tests/restore
python3 -I test_receive_backup.py
```

## Input

stdin: a gzip tar with exactly two regular files, bare names, same TICK:

- `hub-TICK.db`: the copy made by `modules/hub/backup.py`
- `hub-TICK.json`: the manifest

Manifest keys: `last_event_id`, `sha256`, `size`, `schema_version`, `hub_time`, `commit`. The receiver checks the first three; the rest are for `restore-hub` (step 3). `ship-backup` (below) builds exactly this.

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

    cd tests/restore
    python3 -I test_receive_backup.py

Backup size on the VPS: not measured yet (needs the VPS; step 7).

## ship-backup (main host, step 1b, #1834)

`ship-backup` takes an online copy of the hub database (`modules/hub/backup.py`), adds the manifest, and pipes the tar to the VPS over ssh (the forced-command key runs `receive-backup`).

- `ship-backup`: ship now. Exit 0 shipped, 1 failed with one stderr line and a `ship-failed` line in `ship.log`.
- `ship-backup --detach`: what the tick calls. Starts the shipper in its own session and returns 0 at once, so a failed or hung ship never fails or slows a tick.
- The send has a hard timeout (`SHIP_TIMEOUT`, default 120 s); the whole process group is killed.
- env: `HUB_DB`, `VPS_HOST`, `SHIP_SSH_KEY`, `SHIP_KNOWN_HOSTS` (pins the VPS host key: `-o UserKnownHostsFile=FILE -o StrictHostKeyChecking=yes`; the clock installer writes the file from `SHIP_HOST_KEY` in the values file), `SHIP_SEND_CMD` (tests: a directory transport), `SHIP_DIR`, `SHIP_CLOCK_FILE`.
- Tests: `tests/restore/test_ship_backup.py`, and `tests/restore/test_ssh_forced_command.sh` (a real sshd on a high port with a test key; skips with a SKIP line if sshd is missing).
- `tests/`, e.g. `tests/test_preflight_failed_master_log.sh`: restore-preflight-failed writes a master-log jobs line.

## Other files

- `receive-backup`: the VPS end of a backup, an ssh forced command (above).
- `receive-backup-main`: the main host's end of the ship-back, a second forced-command receiver (#1845).
- `takeback`: after a drill the main host takes the hub back, behind a human `--go` (#1845).
- `units/`: the systemd user units, listed below; `units/README.md` says what each does.
- `alert-preflight-failed`: the OnFailure= target of the
  preflight unit; sends one alert on every deadman channel (#2093).
- `restore-hub`: starts the hub from the newest usable backup
  (`--preflight`, `--drill`, or a real restore; #1826).
- `install-vps-user-units.sh`: installs the VPS user units below
  as the VPS user; `--undo` removes them (#2093).
- `install-main-host-units.sh`: root install of the main-host
  clock drop-in that runs `ship-backup`; `--undo` (#2146).
- `units/deadman-check.service` and `units/deadman-check.timer`:
  the deadman check, every minute.
- `units/restore-preflight.service` and
  `units/restore-preflight.timer`: the daily restore preflight.
- `units/restore-preflight-failed.service`: runs only through
  OnFailure= of the preflight; calls `alert-preflight-failed`.
- `units/README.md`: what each unit in that folder does.
