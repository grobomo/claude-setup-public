<!-- Index: modules/hardening README || what each hardening part does, first steps, tests (#2372) -->
# Hardening

Scripts that make a fresh server safer, one topic per directory. Each has its own README with the full first-time steps. Plans and reasons are in `wiki/decisions/` and `wiki/plans/`.

## Parts

- `firewall/`: `manage-firewall.sh` sets firewalld to allow only ssh (default) with a way back. Run by hand by whoever sets up the server.
- `logging/`: journald config (logs kept across reboots) and an audit rules template. Copied into /etc by hand.
- `openscap/`: `scan-cis-compliance.sh` scans against a CIS benchmark and reports. Scan only, changes nothing.
- `selinux/`: `set-selinux-mode.sh` moves SELinux one safe step (disabled, permissive, enforcing); `export-selinux-denials.sh` lists denials.
- `ssh/`: two scripts to switch ssh from password to key-only login, one for the client device and one for the server.

## First steps

1. Read the README in the directory you want, start to end.
2. Keep your provider's web console open as the way back in before touching ssh, firewall or SELinux.
3. Run the script with sudo as that README says. Every script asks first and says what it will change.

## Tests

Each part keeps its tests in its own `tests/` directory. Run one directly, for example:

    bash modules/hardening/firewall/\
      tests/test_manage_firewall.sh

`tests/test_hardening_master_log.sh` (repo `tests/`, no sudo): the ssh and SELinux scripts write master-log lines `hardening.ssh-changed`, `hardening.selinux-changed` (one per real change) and `hardening.failed` (level 2); a run that changes nothing writes none (#2987).

All of them run with `tools/run-local-tests`. The test `tests/test_readmes_name_their_parts.sh` checks that this README names every directory above.
