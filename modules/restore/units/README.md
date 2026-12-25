# modules/restore/units: deadman check and restore preflight (#2457)
<!-- Index: restore units README || deadman and preflight user units for the VPS, how to install and check them -->

Systemd user units for the VPS (paths use %h). They are not main-host units: install-main-host-units.sh does not install them. Part of #1728. The parent README is ../README.md.

## Files
- `deadman-check.service`: a one-shot that runs modules/deadman/deadman-check and alerts when pings or backups go stale (50 s limit). Env file: `~/.config/claude-vps/deadman.env`.
- `deadman-check.timer`: 1 min after boot, then every minute.
- `restore-preflight.service`: a one-shot that runs `restore-hub --preflight`: it checks the clone, disk, backup and secrets, and starts nothing (5 min limit). Env file: `~/.config/claude-vps/restore.env`. On failure systemd runs the unit below.
- `restore-preflight.timer`: once a day, with up to 10 min random delay; a missed run is made up after boot.
- `restore-preflight-failed.service`: sends one alert on every deadman channel; first it writes a level 1 jobs/job.failed line to the master log (#2919). It has no timer: only OnFailure= of the preflight starts it.

## Install
No root for the units: run `modules/restore/install-vps-user-units.sh` as the VPS user (`--undo` removes them). It needs linger on. If linger is off, the script prints the one root line and exits 1: a manager runs that line.

## Check it worked
- `systemctl --user list-timers` shows deadman-check and restore-preflight.
- `systemctl --user start restore-preflight.service` runs the preflight now; a failure sends the alert.
- `journalctl --user -u deadman-check` shows the last checks.
