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

## Files
- `install-security-digest.sh`: installs the daily timer and posts the first digest. Refuses a public repo.
- `post-security-digest.py`: builds the digest from the journal and audit log and posts it as an issue comment.
- `setup-audit-log-reader-group.sh`: root, once: creates group auditread so your user can read /var/log/audit.
- `tests/test_security_digest_master_log.sh`: master-log lines (digest.posted, digest.failed; fake writer).
- `tests/`: `test_security_digest.sh` tests `post-security-digest.py` (fake journalctl and gh); `test_setup_audit_log_reader_group.sh` tests `setup-audit-log-reader-group.sh` (group tools stubbed).

Master log (#2977): writes digest.posted (level 1; the rules file drops it) and digest.failed (level 2) to tools/master-log; best effort.

## First time
    cd ~/claude-setup/modules
    cd monitoring/security-digest
    R=OWNER/PRIVATE-REPO
    sh install-security-digest.sh $R
It posts the first digest right away.

## Check it worked
    S="systemctl --user"
    J="journalctl --user --no-pager"
    $S list-timers weekly-report.timer
    $J -u weekly-report -n 5
and the "Security digest" issue has a new comment.

## Needs
- gh logged in; `systemctl --user` working (linger on).
- Your user can read the system journal (groups wheel, adm or
  systemd-journal; man journalctl).
- For the audit lines: your user can read /var/log/audit
  (auditd.conf log_group; man auditd.conf). Otherwise those lines
  say "could not read the audit log".
  To grant it (as root, once; then log in again or reboot):
      sudo sh setup-audit-*.sh USER
  (group auditread, read only; no sudo rights for USER).
- The repo must be PRIVATE (the installer refuses a public one: the
  digest holds IPs and usernames).

## Undo
    W=modules/claude/weekly-report
    I=$W/install-weekly-report.sh
    sh $I --off post-security-digest
