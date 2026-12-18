# 0015 Security logging: persistent journal + small audit rule set
<!-- Index: 0015 Security logging: persistent journal + audit rules -->

Status: accepted (Claude, 2026-12-06; user put Claude in charge of
approach; sudo plan still shown to the user before the window)

## Context
User: "permission to read journal forever", "persistent log file",
"best security to audit malicious activity". Research:
[2026-12-06-security-logging](../research/2026-12-06-security-logging.md).

## Choice
1. Reading: nothing to grant. wheel already reads the journal (systemd
   tmpfiles ACLs). Not adding systemd-journal group or sudo rules.
2. Persistent journal, SystemMaxUse=1G (disk 28 GB free).
3. auditd: 13 keyed rules (sudoers, identity, sshd, sshkeys,
   auditconf, modules, rootcmd). Not `-e 2` yet: it would block rule
   changes until reboot while we still tune. Later, with CIS.
4. Sudo window audit (claude-sudo-window) compares sudo's journal
   lines with the plan; auditd `rootcmd` is the second, independent
   record (catches commands run inside a sudo'd shell).

## Deferred, with reasons
- FSS sealing: needs the user to keep the verification key off the
  server (phone password manager). Next step; ask user.
- Off-box forwarding: the only real defense against root erasing
  logs. Needs a second machine or a log service; user's call.
- sudo log_output: records typed passwords and output; rootcmd covers
  the command list. Revisit if needed.
- Reading /var/log/audit without sudo (auditd log_group=wheel): later
  window; needs a check of the config syntax first.
- AIDE: with the CIS work (memory).
