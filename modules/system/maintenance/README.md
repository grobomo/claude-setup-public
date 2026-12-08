# maintenance: root jobs that run while Claude is stopped

For small servers where Claude Code uses most of the memory: updates,
package installs and scans run only after Claude has exited. The user
just opens a sudo window. Plan:
`wiki/plans/maintenance-while-claude-stopped.md`.

## Jobs
- `updates`: `apply-system-updates.sh apply` (unattended)
- `dev-tools`: `install-dev-tools.sh` (ShellCheck, gnupg2, git-core)
- `prereqs`: `install-podman-and-man-pages.sh` (podman, man pages)
- `openscap`: `scan-cis-compliance.sh` (scan only)

## Flow (Claude does this inside a sudo window)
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
