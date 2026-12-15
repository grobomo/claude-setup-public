# maintenance: root jobs that run while Claude is stopped

For small servers where Claude Code uses most of the memory: updates,
package installs and scans run only after Claude has exited. The user
just starts a gsu run. Plan:
`wiki/plans/maintenance-while-claude-stopped.md`.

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
3. Claude writes a handoff, touches `~/.local/state/claude-setup/PAUSE`
   and exits.
4. The runner waits (max 10 min) until no Claude holds the lock, runs
   the jobs, writes `~/.local/state/claude-setup/maintenance-result.md`,
   removes PAUSE, and reboots if a newer kernel was installed.
5. The watchdog starts Claude again; it reads the result.

Logs: `/var/log/claude-maint/<time>/`.

## Test
Root in a throwaway container only (CI does this):
`sh tests/test_run_maintenance.sh`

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

