<!-- Index: sysadmin-scan README || daily non-root host checks run by the security runner (#3972) -->
# Sysadmin scan

Scan and report only (#3972, part of #1728). `run-sysadmin-scan.sh` runs every `check-*.sh` here. A check prints `HOST: CHECK: DETAIL` per finding. The runner opens one card per `HOST: CHECK` through `tools/board add`, and not again until the finding clears and returns (state: `~/.local/state/claude-setup/sysadmin-scan/carded`).

Exit: 0 clean, 1 findings (cards opened), 2 a check or the board failed (the others still ran). The security runner counts 1 as a finding, not a failure.

Checks: world-writable, home-modes, sshd-settings (skips if `sshd -T` needs root), logrotate, unrotated-logs, journald-size, failed-units, time-sync, selinux-mode, security-updates. Each reads env overrides (see its header) for tests. Test: `bash modules/monitoring/sysadmin-scan/tests/test_sysadmin_scan.sh`. Why own checks: wiki/decisions/0269-sysadmin-scan-own-checks.md.
