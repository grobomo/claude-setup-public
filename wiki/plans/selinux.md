# Plan: turn SELinux on (disabled -> permissive -> enforcing)
<!-- Index: Turn SELinux on -->

Date: 2026-12-06. Status: building: step 1 done (live mode Permissive, module hardening/selinux/set-selinux-mode.sh built); steps 2-5 left (watch denials, fix them, enforcing, rescan). Audited 2026-12-16. Was: draft for user review. User asked: "lets make a plan to enable
se linux". Needed for CIS Level 1 (decision 0009).

## What SELinux is (plain words)

A second lock on every file and process: even if a program is broken into, it can only
touch what its label allows. Permissive mode only logs what it *would* block; enforcing
mode blocks it.

## Facts on this server (checked 2026-12-06)

- `getenforce`: Disabled. `/etc/selinux/config`: `SELINUX=disabled`, `SELINUXTYPE=targeted`.
- No `selinux=0` on the running kernel's command line (`/proc/cmdline`). Boot entries need
  root to read (step 0 checks them).
- Installed: `selinux-policy-targeted` 42.1.18, `policycoreutils` 3.10, `libselinux-utils`,
  `audit` 4.0.3 (`auditd` active, `ausearch` present). Not installed:
  `policycoreutils-python-utils` (semanage, audit2why), `setroubleshoot-server`.
- `/.autorelabel` already exists (dated 2026-12-05): a full relabel will run on the first
  boot with SELinux on.
- Root filesystem ext4, 1.9 GB used (relabel time should be short: small disk).
- Man pages are not installed on this image.

## Sources

- `selinux(8)` (upstream SELinuxProject source, policycoreutils/libselinux man pages, read
  2026-12-06): permissive "enables the SELinux code, but ... accesses that would be denied
  by policy are permitted but audited"; "The best way to relabel the file system is to
  create the flag file /.autorelabel and reboot"; the `selinux=0` kernel option disables
  SELinux "regardless of what is set in" the config file.
- `fixfiles(8)` (same source): "fixfiles onboot will setup the machine to relabel on the
  next reboot".
- This server's `/etc/selinux/config` comments: revert a kernel-level disable with
  `grubby --update-kernel ALL --remove-args selinux`.
- docs.redhat.com, Fedora docs and CentOS docs refused automated reading (403 / bot check /
  TLS error) on 2026-12-06. Anything below marked **UNVERIFIED** comes from memory.

## Steps (one reboot per step; each step can be undone)

0. **Before:** apply the pending updates and reboot first, so a problem after the SELinux
   reboot is clearly SELinux. User confirms they can reach the provider's web console
   (the way back in if SSH fails). Check boot entries: `sudo grubby --info ALL | grep
   selinux` shows nothing.
1. **Permissive + relabel:** set `SELINUX=permissive`, `fixfiles -F onboot`, reboot. The
   first boot relabels every file and then reboots once more (verified 2026-12-08: `last -x reboot`
   showed two boots a minute apart). Permissive never blocks anything, so this
   step cannot lock us out by itself.
2. **Watch (1-2 days of normal use):** SSH logins, Claude, the config-snapshot timer, the
   work hooks, an SSH key-only trial with `apply 1`. Then list what *would* have been
   blocked: `sudo ausearch -m AVC,USER_AVC -ts boot`.
3. **Fix each denial properly:** usually wrong labels (`restorecon -Rv PATH`) or a boolean;
   never blind `audit2allow` rules. Record each fix in a decision note.
4. **Enforcing, live first:** `sudo setenforce 1` (no reboot; `setenforce 0` undoes it at
   once). Keep the current SSH session open and test a *new* SSH login and the tools. If
   all is well, set `SELINUX=enforcing` in the config and reboot to prove it survives.
5. **Rescan** with `scan-cis-compliance.sh`: the SELinux rules should now pass.

Undo at any point: `sudo setenforce 0` (live), or `SELINUX=permissive` in the config and
reboot.

## What could break (watch in step 2)

- Our files in unusual places: rollback script and job in `/etc/ssh/`, run by
  `systemd-run`; drop-in in `/etc/ssh/sshd_config.d/` (relabel gives it the right label).
- Claude in `~/.local/bin` and user systemd timers: normal users are "unconfined" in the
  targeted policy, so little should change (**UNVERIFIED**; step 2 checks it).
- Memory: SELinux adds a little kernel memory (**UNVERIFIED** how much; check `free`
  before/after).

## How we build it

A small module `hardening/selinux` with `status`, `permissive`, `enforcing`, `undo`
commands, the same phone-friendly style as the other scripts. Honest limit: CI containers
and GitHub's Ubuntu VMs cannot run SELinux, so CI can test only the script logic (status
parsing, config edits on a copy); the real test is this server, one step at a time.

### Module spec (2026-12-08, step 1 done)
`modules/hardening/selinux/set-selinux-mode.sh`, same style as the SSH
module (phone-width text, one file, safety net):
- `status` (no root): live mode, config mode, relabel pending,
  `selinux=0` on the kernel command line.
- `permissive` (root): disabled -> config permissive + `fixfiles -F
  onboot` (reboot needed, it says so; it never reboots by itself);
  enforcing -> `setenforce 0` + config permissive.
- `enforcing [MIN]` (root): only from live Permissive, and only if no
  AVC denials since boot (`FORCE=1` overrides). `setenforce 1` live,
  plus a rollback timer (`systemd-run`, default 3 min) that runs
  `setenforce 0`. The config is NOT changed yet.
- `confirm` (root): stops the rollback timer, config -> enforcing.
- `undo` (root): `setenforce 0`, config -> permissive, timer stopped.
- `denials` (root): AVC count + summary since boot (`ausearch`).
- Test hooks: `SELINUX_CONFIG` (config path), `SELINUX_BIN` (folder
  with getenforce/setenforce/fixfiles/ausearch/systemd-run fakes),
  `SELINUX_TEST_NOROOT=1`. CI runs the logic with fakes.

## Open questions for the user

1. Can you log in through the provider's web console if SSH fails?
2. OK to do the updates reboot first, then SELinux as a separate reboot?
3. OK to install `policycoreutils-python-utils` (distro package: `semanage`, `audit2why`)
   for step 3?
