# scripts/

Setup scripts run on a fresh server.

- `install-prereqs.sh`: installs what a fresh AlmaLinux 10 server needs (packages from modules/system/packages, the GitHub CLI repo with its key check). Modes: `--dry-run` prints every command and runs nothing; `--check` prints PASS/FAIL per step and changes nothing; no flag really installs (needs a terminal and sudo). Plan: wiki/plans/install-prereqs.md.

First time: run `scripts/install-prereqs.sh --dry-run`, read the output, then `--check`.
