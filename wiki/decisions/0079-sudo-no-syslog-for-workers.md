# 0079: stop sudo's syslog copy for worker accounts (#753)

Status: proposed 2026-12-16 (claude3, card #753; manager accepts on
merge, the user taps the gsu run). Narrows 0040 (which asked for
sudo logging, not for three copies). Part of #719,
wiki/plans/disk-under-70.md step 5.

## Context
Each sudo line is written three times: /var/log/sudo.log, syslog
(/var/log/secure) and the journal. Measured 2026-12-16 01:59 CST:
sudo.log +1.7 MB/min, secure +1.0 MB/min. #721 caps file sizes
(size 200M, rotate 7); this removes a duplicate.

## Options
1. `Defaults>claudeN !syslog` (runas match, as the card first
   said). Only covers sudo run AS that account. Most worker sudo
   lines run as root or other accounts, so most would stay.
2. `Defaults:claudeN !syslog` (invoking-user match). Covers every
   sudo line a worker writes, whoever it runs as. Chosen.
3. Global `Defaults !syslog`: also silences the human admin's
   sudo lines in secure. Rejected: loses the normal admin trail.
4. Narrow `log_subcmds` to chosen commands: keeps both copies,
   saves less, and weakens the 0040 audit. Rejected.
5. Leave it, rely on rotation (#721): the duplicate still costs
   writes and rotation churn. Rejected.

## Choice
Option 2: `/etc/sudoers.d/claude-setup-no-syslog` with
`Defaults:claude,claude2,claude3,claude4 !syslog`.
- Kept: sudo.log (audit copy), the I/O logs (0040), auditd.
- Dropped: the syslog line, so also its secure and journal copies.
- Safety: the script refuses to apply unless sudo already has a
  logfile (else worker sudo lines would be logged nowhere); checks
  the file with `visudo -cf` before moving it in; mode 0440;
  `check` prints the live state; `undo` removes only its own file.
- Saves about 1.0 MB/min in secure = 1.44 GB/day (plus the journal
  copy, not measured). sudo.log is unchanged.

## Limits
- Assumes the worker accounts are the main writers (they are the
  automated ones). Re-measure with claude-measure-disk after.
- `tools/audit-as-claude2` reads auditd, not syslog: unaffected.
  Any tool that greps secure or the journal for worker sudo lines
  must read sudo.log instead.

## Sources
- man sudoers (sudo 1.9.17p2, this machine): Default_Type
  (`Defaults:user` vs `Defaults>runasuser`), `syslog`, `logfile`.
- sudo.ws manual, https://www.sudo.ws/docs/man/sudoers.man/
- Community: Reddit not checked (no access; "Reddit: asked via
  broker" in the PR). GitHub/web: no project needed for one line.
