<!-- Index: modules/system README || what each system part does, how to run its tests (#2373) -->
# System

Server upkeep: OS updates, packages, root maintenance jobs and two reminder timers.

## Parts

- `updates/`: `apply-system-updates.sh` shows or applies pending OS updates (never reboots). Run by the user, or by `maintenance/`. See [updates/README.md](updates/README.md).
- `packages/`: `install-dev-tools.sh` (ShellCheck, gnupg2, git-core) and `install-podman-and-man-pages.sh`. Run as root, usually by `maintenance/`.
- `maintenance/`: root jobs that run while Claude is stopped (updates, package installs, log rotation, earlyoom, tmp cleanup). Started by one gsu run. See [maintenance/README.md](maintenance/README.md).
- `dry-run-reminder.service`: user unit; files a card for each ended dry run (`tools/dry-run-reminder due`).
- `dry-run-reminder.timer`: runs that service once a day.
- `manager-reminders.service`: user unit; files manager reminder cards that are due (`tools/file-manager-reminders`).
- `manager-reminders.timer`: runs that service every 10 minutes.

## First steps

1. Read `updates/README.md`, then run `apply-system-updates.sh status` (changes nothing).
2. Follow `maintenance/README.md` for the root jobs.
3. The two timers are user units: copy the `.service` and `.timer` files to `~/.config/systemd/user/` and run `systemctl --user enable --now NAME.timer`. The services expect the repo at `~/claude-setup`.

## Run the tests

    cd modules/system/updates/tests
    bash test_apply_system_updates.sh
    cd ../../packages/tests
    for t in test_*; do bash $t; done
    cd ../../maintenance/tests
    for t in test_*; do bash $t; done
    cd ../../../../tests
    bash test_network_system_readme.sh

Five tests stop with FATAL for a normal
user: they need root in a container, and
CI runs them (test-modules.yml). That is
not a failure. They are:

- Test `test_apply_system_updates.sh`
- Test `test_install_dev_tools.sh`
- Test `test_install_podman_and_man_pages.sh`
- Test `test_run_maintenance.sh`
- Test `test_setup_log_rotation.sh`

Or run the rest with `tools/run-local-tests`.
