# maintenance: root jobs that run while Claude is stopped

For small servers where Claude Code uses most of the memory: updates,
package installs and scans run only after Claude has exited. The user
just starts a gsu run. Plan:
`wiki/plans/maintenance-while-claude-stopped.md`.

## Parts

- `install-claude-maintenance.sh`: installs root-owned copies of the scripts in `/usr/local/lib/claude-maint`.
- `run-maintenance-while-claude-stopped.sh`: the runner (see Flow).
- `start-maintenance-detached.sh`: root; starts the runner as a transient systemd timer unit (90 s) for the named jobs and returns, so a gsu batch ends first (#4087).
- `check-root-free.sh`: read-only; exit 1 unless `/` has 1024 MB free (first step of `wiki/queue/3998.steps`, #4087).
- `enable-kernel-psi.sh`: turns on kernel PSI (see its section).
- `setup-earlyoom.sh`: installs earlyoom (see its section).
- `measure-disk.sh`: read-only disk measure (see Disk).
- `setup-log-rotation.sh`: caps `sudo.log` and `/var/log/secure` (see Disk).
- `setup-disk-root-caps.sh`: caps the journal at 300M (drop-in, rotate, vacuum) (#4149, RCA 0064).
- `setup-sudo-no-syslog.sh`: stops sudo's duplicate syslog copy.
- `prune-sudo-io-logs.sh`: deletes old sudo I/O log sessions.
- `summarize-sudo-log.sh`: read-only count of what fills `sudo.log` (per hour and run-as user, top programs, longest record; for the top 3 programs also the parent program x argv length band, approximate, #4069, RCA 0041; program paths only, never arguments; `wiki/queue/2740.steps` -> `/var/log/claude-disk/sudo-log-summary.txt`, #2740).
- `clean-own-tmp.sh`: deletes a worker's own old temp entries.
- `tests/`: the tests named in each section.

## Jobs
- `updates`: `apply-system-updates.sh apply` (unattended)
- `dev-tools`: `install-dev-tools.sh` (ShellCheck, gnupg2, git-core)
- `prereqs`: `install-podman-and-man-pages.sh` (podman, man pages)
- `openscap`: `scan-cis-compliance.sh` (scan only)

## Flow (Claude does this inside a gsu run)
1. `sudo sh install-claude-maintenance.sh`
   (root-owned copies in /usr/local/lib/claude-maint)
2. Schedule the run, e.g.:
   `sudo systemd-run --unit=claude-maint --on-active=90s /usr/local/lib/claude-maint/run-maintenance-while-claude-stopped.sh updates dev-tools openscap`
   In a gsu batch (approval queue) use the pinned `start-maintenance-detached.sh JOB...`: it does the same and returns, so the batch ends before the runner waits, ends Claude or reboots (#4087).
3. Claude writes a handoff, touches `~/.local/state/claude-setup/PAUSE`
   and exits.
4. The runner first touches PAUSE and pauses the local workers (one `STOP-ONE` switch per worker, #4087; since v3 the worker list is `WORKERS=` of `/etc/claude-sudo-window.conf`, and PAUSE, STOP-ONE, the lock and the result are in the home of `PLANUSER=`, Claude's account, not `USER=`, the gsu account; `USER=` only when the conf has no `PLANUSER=`, #4144, RCA 0063): a running worker claude or the manager's own claude gets 120 s, then TERM, then KILL; the switches it wrote are removed at the end, also on abort. Then it waits (max 10 min) until no Claude holds the lock, runs
   the jobs, writes `~/.local/state/claude-setup/maintenance-result.md`,
   removes PAUSE, and reboots if a newer kernel was installed.
5. The watchdog starts Claude again; it reads the result.

Logs: `/var/log/claude-maint/<time>/`.

## Test
Root in a throwaway container only (CI does this):
`sh tests/test_run_maintenance.sh`. As a normal user: `bash tests/test_maintenance_pauses_workers.sh` (fake id/runuser), `bash tests/test_maintenance_plan_user.sh` (repo root; PLANUSER and WORKERS from the conf, #4144) and `sh tests/test_check_root_free.sh` (the 1 GB check of `wiki/queue/3998.steps`).

## enable-kernel-psi.sh (#649)
Turns on kernel pressure stall information (PSI), which the #636
worker auto-scaler and `check-memory-pressure.py` need. RHEL-family
kernels ship with `CONFIG_PSI_DEFAULT_DISABLED=y`, so `/proc/pressure`
is missing until the boot argument `psi=1` is set and the machine
reboots.

- `sh enable-kernel-psi.sh status`: `on` (/proc/pressure/memory
  exists), `set-needs-reboot` (psi=1 in the default kernel's args),
  `off`, or `unknown-run-as-root` (grubby cannot read the boot
  config as a normal user; never reported as `off`).
- `enable [--dry-run]`: runs `grubby --update-kernel=ALL --args=psi=1`
  only when needed, then says "reboot needed". Safe to repeat.
- `disable [--dry-run]`: rollback, `--remove-args=psi=1`.
- It never reboots. Use the normal reboot path afterwards.
- Approval queue: `wiki/queue/649.steps` installs the script as
  `/usr/local/sbin/claude-enable-kernel-psi` (pinned sha256) and runs
  `enable`. Editing the script means a new sha256 in that file.
- Test: `sh tests/test_enable_kernel_psi.sh` (fake grubby, no root).

Sources: [kernel PSI doc](https://docs.kernel.org/accounting/psi.html)
(the `psi=` boot parameter); `grubby --help` on this machine
(`--update-kernel`, `--args`, `--remove-args`, `--info`; there is no
man page installed). The RHEL 10 grubby chapter (docs.redhat.com,
"Configuring kernel command-line parameters") was not fetched by
the worker: check it when reviewing.

## setup-earlyoom.sh (#661, phase D of #636)
Installs earlyoom, an early user-space OOM killer (decision
[0073](../../../wiki/decisions/0073-auto-scale-workers.md), review
[0074](../../../wiki/decisions/0074-review-earlyoom.md)).

- `sh setup-earlyoom.sh status`: `package=yes|no service=... config=ours|package-default|absent`.
- `install MANAGER_USER [--dry-run]`: installs the pinned package
  `earlyoom-1.9.0`, saves the package config once, writes
  `/etc/default/earlyoom` (kill when both memory and swap are low;
  avoid sshd/systemd; prefer test tools), adds two drop-ins for the
  manager account (`OOMScoreAdjust=-500` on `user@UID.service`,
  `MemoryLow=400M` on `user-UID.slice`) and starts the service.
- `rollback [--dry-run]`: disables the service, removes the package,
  restores the saved config, removes only drop-ins it wrote.
- Idempotent, never reboots. The drop-ins reach running manager
  services after the next reboot.
- Approval queue: `wiki/queue/661.steps` (pinned sha256 of the
  script, runs `install`). Editing the script means a new sha256.
- Test: `sh tests/test_setup_earlyoom.sh` (fake dnf, systemctl, rpm
  and a fake root dir; no root). Not tested live: needs sudo.

Sources: `man earlyoom` and the unit file from the EPEL rpm (read
from a downloaded, not installed, package);
[systemd.exec](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html)
(OOMScoreAdjust);
[systemd.resource-control](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html)
(MemoryLow).


## Disk: measure and cap logs (#721, part of #719)
On 2026-12-15 `/` was 83% full, mostly `sudo.log` (no rotation rule)
and `/var/log/secure`. Two fixed root scripts, run by the approval
queue (`wiki/queue/721.steps`, pinned sha256):

- `measure-disk.sh` -> `/usr/local/sbin/claude-measure-disk GROUP`.
  Read-only: `df /` and `du -sxh` of /var/log/*, /home/*, coredump,
  dnf cache, /tmp, /var/tmp into `/var/log/claude-disk/measure.txt`
  (root:GROUP 640). Claude reads it without root.
- `setup-log-rotation.sh` -> `claude-setup-log-rotation apply|check|rollback`.
  `apply` writes `/etc/logrotate.d/claude-setup-sudo` and
  `claude-setup-secure` (size 200M, rotate 7, compress, `dateformat -%Y%m%d-%s`, create
  0600; the dateformat is why a 2nd rotation on one day works, #1088),
  removes the `/var/log/secure` line from `/etc/logrotate.d/rsyslog`
  (original saved in `/var/lib/claude-disk/rsyslog.orig`; a second
  stanza for one file makes logrotate fail), adds a
  `logrotate.timer` drop-in (hourly) and `/etc/tmpfiles.d/tmp.conf`
  (10 days for /tmp and /var/tmp). Then it runs `logrotate -d` on the
  whole config and rolls itself back on "duplicate log entry". It
  never runs a bare `logrotate -f`. Safe to repeat.
- Undo: `claude-setup-log-rotation rollback` (rotated .gz stay).
- Check by hand afterwards: `ls -la /var/log/sudo.log*`,
  `systemctl list-timers logrotate.timer`, `rpm -V rsyslog` (the
  edited stanza shows as changed: expected).
- Test, real root in a container (CI job `maintenance`):
  `podman run --rm -v "$PWD:/w:Z,ro" -w /w almalinux:10 sh modules/system/maintenance/tests/test_setup_log_rotation.sh`

## Stop sudo's duplicate syslog copy (#753)

`setup-sudo-no-syslog.sh` -> `claude-setup-sudo-no-syslog apply [USER...]|check|undo`
(`wiki/queue/753.steps`, decision 0079). `apply` writes
`/etc/sudoers.d/claude-setup-no-syslog`
(`Defaults>claude2,claude3,claude4,claude5 !syslog`, mode 0440;
runs AS a worker only; refuses `claude`, root and the gsu window account) after
`visudo -cf` accepts it, and refuses if sudo has no logfile.
`sudo.log` and the I/O logs stay; the syslog copy (secure, journal)
stops. `check` changes nothing. `undo` removes only its own file.
Test (no root): `sh modules/system/maintenance/tests/test_setup_sudo_no_syslog.sh`.

## prune-sudo-io-logs.sh (#754, part of #719)
Decision 0040 turned on sudo I/O logs (`log_output`) for the worker accounts; nothing ever deleted them. This deletes sessions older than N days (decision 0080: 90). Installed by the approval queue as `/usr/local/sbin/claude-prune-sudo-io-logs` (`wiki/queue/754.steps`, pinned sha256; editing the script means a new sha256 there).

- `run --days N [--dry-run]`: a session is old when its `timing` file was last written more than N days ago (`find -mtime +N`); its dir goes whole, then any parent left empty (`rmdir` only). Prints each dir and size (first 50), the total, and the log dir size after. `--dry-run` deletes nothing.
- `install --days N`: `claude-prune-sudo-io-logs.service` + `.timer` (daily, `Persistent=true`), enabled, then `check`.
- `check`: this timer and `systemd-tmpfiles-clean.timer` (it applies the /tmp 10-day rule from #721) must be active.
- `rollback`: disables and removes the timer. Deleted logs stay deleted.
- Safety: never follows symlinks (`find -P`, `rm -r` removes a link, not its target), stays on one filesystem, N must be 30..3650. The log dir is `iolog_dir` from sudoers (default `/var/log/sudo-io`); a value with `%` escapes, or set twice, is refused.
- Test (no root, fake tree and systemctl): `sh tests/test_prune_sudo_io_logs.sh`
- Master log (#2985): a real run that removed something writes one `maintenance.pruned` line (level 1); a run that removed nothing, or `--dry-run`, writes none. `run-maintenance-while-claude-stopped.sh` writes one `maintenance.failed` line (level 2) per failed job. Test (no root): `bash tests/test_maintenance_master_log.sh`.

Sources: sudoers(5) on this machine (sudo-1.9.17): `iolog_dir` (default /var/log/sudo-io), `iolog_file` (default `%{seq}`), no expiry option. find(1): `-P`, `-mtime`.

## clean-own-tmp.sh (#1142)

Run as each worker (no root): deletes the worker's own top-level entries in /tmp and /var/tmp older than 2 days. Keeps anything with content newer than that, a live cwd of the worker's processes, or a git worktree still registered in one of the worker's repos (`git worktree prune` runs first). Symlinks are never followed. Since #2448 it also runs `git worktree remove` (never --force; the branch stays) on each registered worktree of those repos other than the main one, such as the `.wtN` dirs inside a clone, when nothing in it is newer than 2 days, no process of the worker has its cwd in it, and `git status --porcelain` is empty. `--dry-run` lists entries and the total. Since #2545 there is no timer of its own: the clock runs it daily at 03:00 as the claude user (`modules/clock/user-jobs.d/clean-own-tmp`), and each worker runs it in the background at every run start (`tools/route-start`). By hand: `sh clean-own-tmp.sh --dry-run`. Test: `bash tests/test_clean_own_tmp.sh`.
