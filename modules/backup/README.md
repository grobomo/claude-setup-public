<!-- Index: modules/backup README || what each backup part does, how to test it (#2371) -->
# Backup

Backs up the Claude state and the personal configs, checks the backups, and logs network traffic against the quota. Plan: [wiki/plans/backup-and-recovery.md](../../wiki/plans/backup-and-recovery.md).

## Files

- `restic/`: restic scripts. `backup-claude-state.sh` makes one backup, `maintain-backup-repo.sh` applies retention and checks the repo, `verify-backup-restore.sh` restores the latest snapshot in a throwaway container. Run by timers; repo and password file come from a config file.
- `config-snapshot/`: saves and restores personal configs, and sends client configs. Has its own README.
- `log-network-traffic.sh`: daily traffic log from /proc/net/dev and a quota alert. Run once a day by a timer.

## First steps

1. Read the plan above.
2. Make a config file with the repo and password file paths (see the header of `restic/backup-claude-state.sh`). Default: `~/.config/claude-setup/backup.conf`.
3. Make the repo once. Use the two values from the config file: `REPO` is `RESTIC_REPOSITORY`, `PWFILE` is `RESTIC_PASSWORD_FILE`.

   ```
   restic init \
     --repo "$REPO" \
     --password-file "$PWFILE"
   ```

4. Back up by hand:

   ```
   bash modules/backup/restic/\
   backup-claude-state.sh
   ```

5. Check it restores:

   ```
   bash modules/backup/restic/\
   verify-backup-restore.sh
   ```

   Exit 0 means the check passed.

## Tests

From the `tests/` dir:

```
bash test_backup_claude_state.sh
bash test_maintain_backup_repo.sh
bash test_verify_backup_restore.sh
bash test_log_network_traffic.sh
```
