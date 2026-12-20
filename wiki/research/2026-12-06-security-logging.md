# Research: logging to audit malicious activity (2026-12-06)
<!-- Index: Logging to audit malicious activity -->

Question (user): best journal/log setup to audit malicious activity,
including by Claude when it holds temporary root.

## Facts on this server (command output, 2026-12-06)
- Journal is volatile: `/usr/lib/systemd/journald.conf` has
  `#Storage=auto`; `/var/log/journal` missing; files only in /run.
- The user's user can already read the whole system journal: wheel
  ACLs from `/usr/lib/tmpfiles.d/systemd.conf` lines 24-32 (also for
  /var/log/journal). No sudo needed to read.
- auditd 4.0.3 and rsyslog are active; audit rules and
  /var/log/audit (0700) are root-only.
- sudo 1.9.17 logs every command to the journal (`COMMAND=...`).

## Options (official docs)
| What | Protects against | Limit |
|---|---|---|
| Persistent journal | losing history at reboot | root can delete it |
| FSS sealing | unnoticed edits to old entries | not deletion; verify key must live off-server |
| auditd rules | edits to sudoers/passwd/ssh; root commands | root can stop auditd unless `-e 2` |
| sudo I/O logs | not knowing what a sudo shell did | records typed passwords; disk |
| Off-box forwarding | root erasing history | needs a second machine |
| AIDE | unnoticed file changes | needs a baseline; CPU/memory |

Sources:
- journald.conf(5): Storage=, SystemMaxUse= (10% of fs, max 4G), Seal=
  https://www.freedesktop.org/software/systemd/man/latest/journald.conf.html
- journalctl(1): --setup-keys ("The verification key should be stored
  externally"), --verify
  https://www.freedesktop.org/software/systemd/man/latest/journalctl.html
- systemd-journal-upload(8): https by default
  https://www.freedesktop.org/software/systemd/man/latest/systemd-journal-upload.html
- auditctl(8): `-w` deprecated; `-e 2` immutable until reboot
  https://man7.org/linux/man-pages/man8/auditctl.8.html
- auditd.conf(5) (upstream tag v4.0.3): log_group
  https://github.com/linux-audit/audit-userspace
- sudoers(5): log_input/log_output, log_subcmds (1.9.8+)
  https://www.sudo.ws/docs/man/sudoers.man/
- AIDE: https://aide.github.io/

## Community opinion (Reddit, not official docs)
- r/linuxadmin "question about auditd": too many rules flood logs and
  forwarding; tag your own rules with keys and filter by them.
  https://reddit.com/r/linuxadmin/comments/128q2z3/question_about_auditd/
- r/linuxadmin "instant SSH login notifications": pam_exec script that
  pushes to ntfy on every login; "if I get alerts when I haven't just
  connected, I should be worried."
  https://reddit.com/r/linuxadmin/comments/1wjuwt6/whats_your_setup_for_instant_ssh_login/

## Existing projects (web search "best practice auditd rules github")
- Neo23x0/auditd: widely used baseline (Gov.uk + PCI/NISPOM lineage).
  https://github.com/neo23x0/auditd
- steveandreassend/linux_auditd: CIS + STIG for RHEL 9.
  https://github.com/steveandreassend/linux_auditd
Not adopted now: large rule sets are noisy and memory-heavy on a
450 MB server. Our 13 rules use the same patterns; revisit with the
CIS work. Any adoption goes through rule 6 first.
