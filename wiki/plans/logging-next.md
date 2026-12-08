# Plan: logging next steps (#7)

Status: approved by the user 2026-12-07 ("Yes to do all of them in one
sudo window"). Builds on [decision 0015](../decisions/0015-security-logging.md)
and modules/hardening/logging. Order: 3, 2 (no sudo), then 1 + 4 (one window).

## Facts (checked 2026-12-07 on this server)
- My user (wheel) reads the whole journal without sudo: man journalctl
  "Members of the groups systemd-journal, adm, and wheel can read all
  journal files"; `journalctl -u sshd` works. So 3 and 2 need NO sudo.
  After #8 (Claude without wheel) its user needs group systemd-journal.
- /var/log/audit is `drwx------ root root`: auditd.conf `log_group`
  alone is not enough, the folder needs group r-x too.
- auditd.service has RefuseManualStop=yes: `systemctl restart auditd`
  is refused. Restart with `service auditd restart` (RHEL way; from
  memory, verify in RHEL 10 docs before the sudo plan).

## 3. SSH login alerts (no sudo, highest value) -- DONE 2026-12-07 23:12 CST
Built as modules/monitoring/ssh-login-alert: a 1-minute timer + journal
cursor instead of `journalctl -f` (an outage only delays alerts).
A user service follows the journal (`journalctl -f -u sshd`) and, for
each "Accepted ... for USER from IP" line, posts a short note to a GitHub
issue in claude-setup-private (label ssh-login, owner @mentioned so
GitHub Mobile pings: WRONG when the token is the owner's own, GitHub
skips your own activity; fix: a machine account, claude-comms#6). All logins, the user's included (user, #7).
- No PAM or sshd change: cannot block a login, cannot lock anyone out.
- IPs go only to the PRIVATE repo. Rate limit: max 1 post/min, extra
  logins batched into the next post.
- Tests: fake journal lines -> one post per accepted login, none for
  failed/invalid; batching; gh failure retried, never crashes.

## 2. Daily security digest (no sudo) -- DONE 2026-12-07 23:37 CST
Built as modules/monitoring/security-digest (first digest posted live).
Timer, once a day: counts + top lines since yesterday (accepted logins,
failed logins by count, sudo commands, audit `rootcmd` events once 4 is
in), posted as a comment on one digest issue in claude-setup-private.
Off-box copy: not real time, but out of reach of a later root attacker.

## 1. FSS sealing (sudo)
`journalctl --setup-keys` makes the sealing key (stays on host, in the
journal folder) and prints the verification key (man journalctl). The
user stores the verification key OFF the server (password manager);
it is shown once in the sudo window output and never written to a
file or GitHub. Seal= defaults to yes when a key exists (man
journald.conf). Check: `journalctl --verify --verify-key=KEY`.

## 4. auditd log_group (sudo)
auditd.conf `log_group = wheel`; `chgrp wheel /var/log/audit`;
`chmod 0750 /var/log/audit`; restart auditd. Check without sudo:
`ausearch -k rootcmd -ts recent`. Open: does auditd reset the folder
mode on start? Check after a restart (in the window).

## Undo
3/2: disable the user units. 1: remove the sealing key file
(/var/log/journal/MACHINE-ID/fss), Seal=no. 4: log_group = root, folder
back to 0700 root:root, restart auditd.

## Second VPS (user, #7, 2026-12-07: "C) both")
A new VPS, reached with a dedicated key (~/.ssh/id_ed25519_vps2), for
(a) a fresh-server test of the whole setup, and (b) log forwarding
between the two servers (research + plan first: journal-upload/remote
vs rsyslog TLS). Waiting on: OS choice, IP + login user.
