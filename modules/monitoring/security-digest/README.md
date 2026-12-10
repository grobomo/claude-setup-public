# monitoring/security-digest

Once a day (07:00 local) the server posts a security summary as a
comment on one issue in a PRIVATE GitHub repo:
- successful SSH logins (grouped by user, IP, method)
- password logins (should be 0 with key-only login; loud if not)
- failed SSH attempts: count, number of IPs, top 5 IPs (bots)
- sudo commands, and sudo password failures
- root commands by logged-in users (audit key rootcmd)
- token-file reads by other users (audit key tokenread; 0 is
  normal; rules: wiki/plans/token-read-audit.md)

Why: an off-server copy. Someone who gets root later can wipe the local
logs, but not yesterday's digest. A quiet day still posts "0", so a
missing digest means the digest itself is broken.
Plan: wiki/plans/logging-next.md (option 2).

## First time
    cd ~/claude-setup/modules/monitoring/security-digest
    sh install-security-digest.sh OWNER/PRIVATE-REPO
It posts the first digest right away.

## Check it worked
    systemctl --user list-timers post-security-digest.timer
    journalctl --user -u post-security-digest -n 5 --no-pager
and the "Security digest" issue has a new comment.

## Needs
- gh logged in; `systemctl --user` working (linger on).
- Your user can read the system journal (groups wheel, adm or
  systemd-journal; man journalctl).
- For the audit lines: your user can read /var/log/audit
  (auditd.conf log_group; man auditd.conf). Otherwise those lines
  say "could not read the audit log".
  To grant it (as root, once; then log in again or reboot):
      sudo sh setup-audit-log-reader-group.sh USER
  (group auditread, read only; no sudo rights for USER).
- The repo must be PRIVATE (the installer refuses a public one: the
  digest holds IPs and usernames).

## Undo
    systemctl --user disable --now post-security-digest.timer
    rm ~/.config/systemd/user/post-security-digest.*
