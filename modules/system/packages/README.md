# system/packages: install the base packages

<!-- Index: system/packages README || dev tools, podman, man pages -->

Shell scripts that install packages with `dnf` (EL 10: AlmaLinux, RHEL, Rocky). Each one refuses to run without root and exits when `dnf` is missing.

- `install-dev-tools.sh`: installs ShellCheck (from EPEL), gnupg2 and git-core (distro repos). Picks AlmaLinux's EPEL rebuild on the x86_64_v2 build, Fedora's epel-release elsewhere. Decision 0018.
- `install-podman-and-man-pages.sh`: installs podman, man-db and man-pages from the distro repos, then reinstalls the packages whose man pages the wiki cites (a minimal image strips them). Card #38, decision 0003.
- `tests/`: `test_install_dev_tools.sh` and `test_install_podman_and_man_pages.sh`. Real installs: run them as root in a throwaway container, not on the server.

Where the lists are used: `modules/system/maintenance/install-claude-maintenance.sh` copies both scripts into the maintenance job folder, and `run-maintenance-while-claude-stopped.sh` runs them as the jobs `dev-tools` and `prereqs` (Claude stopped, so dnf has the RAM). The remote-worker builder uses `install-dev-tools.sh` too (`modules/vps-builder/roles/vps_remote_workers/tasks/lint-tools.yml`).

## How to check it works

- After a run: `shellcheck --version`, `podman --version` and `man -w sudo` each print a result.
- `modules/system/maintenance/tests/test_run_maintenance.sh` checks the jobs call these scripts. It needs root, so it runs in a container or CI only.
