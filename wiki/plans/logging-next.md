# Plan: logging next steps (#7)
<!-- Index: Logging next steps (#7) || approved: login alerts, digest, FSS, auditd group -->

Status: done 2026-12-08 (#7). Items 3, 2, 4 built; item 1 (FSS sealing) dropped 2026-12-08 (not possible on AlmaLinux 10). Approved by the user 2026-12-07.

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

## 1. FSS sealing (sudo) -- DROPPED 2026-12-08 (user, #7: "Yes close")
Not possible on AlmaLinux 10: systemd 257 is built without GCRYPT
(`systemctl --version`: -GCRYPT); `journalctl --setup-keys` says
"compiled without FSS support". Off-server copy: the daily digest.
`journalctl --setup-keys` makes the sealing key (stays on host, in the
journal folder) and prints the verification key (man journalctl). The
user stores the verification key OFF the server (password manager);
it is shown once in the sudo window output and never written to a
file or GitHub. Seal= defaults to yes when a key exists (man
journald.conf). Check: `journalctl --verify --verify-key=KEY`.

## 4. auditd log_group (sudo) -- DONE 2026-12-08 02:01 CST
Digest counts `rootcmd` events: DONE 2026-12-08 02:45 (`/usr/sbin/ausearch`,
not on the user PATH, lesson 13; current log file only). Rotated logs
from before the change stay root-only.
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

## Sudo window 2 draft (after the SELinux window; 1 + 4 together)
Checked 2026-12-07: RHEL 10 docs say use `service` for auditd stop/
restart, `systemctl` only for enable/status ("Starting and controlling
auditd", RHEL 10 Risk reduction and recovery operations).

4. auditd group read (Claude runs these):
    $ sudo grep -n ^log_group /etc/audit/auditd.conf
    $ sudo sed -i s/^log_group\ =\ root$/log_group\ =\ wheel/ /etc/audit/auditd.conf
    $ sudo chgrp wheel /var/log/audit
    $ sudo chmod 0750 /var/log/audit
    $ sudo service auditd restart
   Then, no sudo: ls -l /var/log/audit; ausearch -k rootcmd -ts today.
   Rotated logs (audit.log.N) may stay root-only: check, add
   `chgrp wheel` + `chmod g+r` on them only if needed.
1. FSS: the USER runs this one, in their own SSH session (not Claude):
    sudo journalctl --setup-keys
    sudo journalctl --rotate
   Why the user: the verification key it prints must never be stored on
   the server, and everything Claude runs ends up in its transcript
   there. Save the key in the phone's password manager. Check (Claude,
   no sudo): journalctl --header shows sealing; later `journalctl
   --verify --verify-key=KEY` (the user, with the key).
