# backup/restic

Backs up the Claude state of one server to a restic repository, keeps it tidy, and proves
it can be restored. Plan: wiki/plans/backup-and-recovery.md; decision 0006.

## Files

- `backup-claude-state.sh`: one `restic backup` (tag `claude-state`) of `~/.claude` settings
  and projects, `~/.claude.json`, `~/.local/state/claude-setup`, git folders in your home,
  and an rpm/dnf inventory. Logins and keys (`.credentials.json`, `~/.config/gh`, `~/.ssh`,
  `id_*`) are excluded. Appends one line per run to the backup log. Exit 3 = some files
  unreadable, snapshot still made.
- `maintain-backup-repo.sh`: `forget [--no-prune]` keeps 24 hourly, 14 daily, 8 weekly,
  12 monthly snapshots and prunes; `check` runs `restic check --read-data-subset=5%`.
  `forget` needs the maintenance key (an append-only login cannot delete).
- `verify-backup-restore.sh`: monthly test. Restores the latest snapshot into a throwaway
  podman container (no network, read-only) and compares sha256 with the live files. Exit 1
  on a mismatch or an empty restore. Needs podman and an already pulled image.

## What it expects (names only)

One config file, `~/.config/claude-setup/backup.conf` (or `$BACKUP_CONFIG`), `KEY=VALUE`
lines, read as text, never sourced:

- `RESTIC_REPOSITORY`: required, e.g. `/PATH/TO/repo` or `rest:URL` / `s3:URL` placeholders.
- `RESTIC_PASSWORD_FILE`: required; path to a file of mode 600 holding the repository
  password (refused if group or other can read it). The password is never in the config.
- Optional: `BACKUP_EXTRA_PATHS`, `BACKUP_LOG`, `BACKUP_INVENTORY` (`no` skips), `BACKUP_PROJECTS` (`no` skips).

Remote repositories may also need their own provider credentials in the environment of
the caller; do not put them in the config (unknown keys are refused).

## First steps

1. Install `restic`; write the password file with `chmod 600`.
2. Create `backup.conf` with the two required keys.
3. Initialise the repository once, by hand (the script never does): `restic init` with the
   same repository and password file.
4. `bash backup-claude-state.sh`. Expect restic's summary with an "Added to the repository"
   line, and one new line in `~/.local/state/claude-setup/backup.log` ending `exit=0`.
5. `bash maintain-backup-repo.sh check`, then `bash verify-backup-restore.sh`.

Tests: `tests/test_backup_claude_state.sh`, `tests/test_maintain_backup_repo.sh`,
`tests/test_verify_backup_restore.sh`.
