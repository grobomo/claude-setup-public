<!-- Index: sysadmin-scan README || daily non-root host checks run by the security runner (#3972) -->
# Sysadmin scan

Scan and report only (#3972, part of #1728). `run-sysadmin-scan.sh` runs every `check-*.sh` here. A check prints `HOST: CHECK: DETAIL` per finding. The runner opens one card per `HOST: CHECK` through `tools/board add`, and not again until the finding clears and returns (state: `~/.local/state/claude-setup/sysadmin-scan/carded`).

Exit: 0 clean, 1 findings (cards opened), 2 a check or the board failed (the others still ran). The security runner counts 1 as a finding, not a failure.

Each check reads env overrides (see its header) for tests. Why own checks: wiki/decisions/0269-sysadmin-scan-own-checks.md.

## Files

- `run-sysadmin-scan.sh`: the runner (above).
- `lib.sh`: shared helper; `finding` prints the `HOST: CHECK: DETAIL` line.
- `check-world-writable.sh`: world-writable files in the watched dirs.
- `check-home-modes.sh`: home dir not group/other writable; `~/.ssh` 700; keys 600.
- `check-sshd-settings.sh`: risky sshd settings (skips if `sshd -T` needs root).
- `check-logrotate.sh`: logrotate config errors.
- `check-unrotated-logs.sh`: big logs with no rotated copy.
- `check-journald-size.sh`: journal disk use over the limit.
- `check-failed-units.sh`: failed systemd units.
- `check-time-sync.sh`: clock not synchronised.
- `check-selinux-mode.sh`: SELinux not enforcing.
- `check-security-updates.sh`: pending security updates.
- `tests/`: `bash modules/monitoring/sysadmin-scan/tests/test_sysadmin_scan.sh`.
