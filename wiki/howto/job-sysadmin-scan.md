# Job: sysadmin-scan
<!-- Index: Job sysadmin-scan || daily non-root host checks, one card per finding (#3972) -->

Status: built (#3972). Code: `modules/monitoring/sysadmin-scan/run-sysadmin-scan.sh`; its README lists the ten checks, decision 0269 says why they are our own.

- What it does: runs every `check-*.sh` (world-writable files, home modes, sshd settings, logrotate, unrotated logs, journald size, failed units, time sync, SELinux mode, security updates), scan and report only. One card per `HOST: CHECK` finding, and not again until the finding clears and returns.
- When: daily, called by the security runner (`modules/monitoring/security-checks/run-security-checks.sh`). Exit 0 clean, 1 findings (cards opened), 2 a check or the board failed.
- Reads: the host (no root). Writes: cards through `tools/board add` and the state file `~/.local/state/claude-setup/sysadmin-scan/carded`.
- Log: the security runner's output (its journal) and the cards.
- Turn off: remove the call in `run-security-checks.sh` in a reviewed PR, or delete one `check-*.sh` to drop one check.
- Card: #3972 (part of #1728).
