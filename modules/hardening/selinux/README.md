# hardening/selinux

Turns SELinux on one safe step at a time: disabled -> permissive ->
enforcing. Plan, reasons and sources: wiki/plans/selinux.md.

SELinux in plain words: a second lock on every file and process. In
**permissive** mode it only logs what it would block; in
**enforcing** mode it blocks it.

## Parts
- `set-selinux-mode.sh`: status, permissive, denials, enforcing trial, confirm and undo.
- `export-selinux-denials.sh`: copies the SELinux denial records since a date into a file Claude can read (run as root by the approval queue).
- `tests/`: test of `set-selinux-mode.sh` against fake SELinux tools.

## First-time steps (RHEL family: AlmaLinux, Rocky, Fedora)

Have your provider's web console ready (the way back in).

    F=set-selinux-mode.sh
    sh $F status

1. Permissive (a reboot relabels all files and reboots once more):

       sudo sh $F permissive
       sudo systemctl reboot

2. Use the server normally for 1-2 days, then list what SELinux
   would have blocked, and fix each (labels or booleans):

       sudo sh $F denials

   To let Claude review them without root, the approval queue
   installs `export-selinux-denials.sh` as a fixed root-owned
   script and runs it (wiki/queue/6.steps). It copies the AVC
   and USER_AVC records since a date into
   /var/log/claude-selinux/denials.txt (root:GROUP, 640).

3. Enforcing as a TRIAL: live, not saved, back to permissive by
   itself after 3 minutes (or `enforcing 10` for 10). Log in again
   in a NEW ssh session and test your tools, then keep it:

       sudo sh $F enforcing
       sudo sh $F confirm

Undo any time: `sudo sh $F undo` (permissive now and at boot).

## Safety
- `enforcing` refuses unless SELinux is permissive now and no
  denials were logged since boot (`FORCE=1` overrides the second).
- The rollback timer is started BEFORE enforcing is switched on; if
  it cannot start, nothing changes.
- The config is backed up next to itself (`config.bak-...`).
- It never reboots by itself.

## Limits
- Needs systemd for the trial timer, and `ausearch` (audit package)
  for `denials`.
- Debian/Ubuntu ship AppArmor, not SELinux; there `status` shows
  Disabled and nothing else applies.

## Tests
`tests/test_set_selinux_mode.sh` runs the script against fake
SELinux tools and a config copy (safe anywhere; CI: AlmaLinux,
Debian, Alpine). CI cannot run SELinux itself, so the real test is
a real server, one step at a time.
