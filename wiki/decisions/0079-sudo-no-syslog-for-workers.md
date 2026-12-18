# 0079: stop sudo's syslog copy for worker accounts (#753)
<!-- Index: 0079: stop sudo's syslog copy for workers (#753) -->

Status: accepted 2026-12-16 (manager, on merge of PR 529); was proposed 2026-12-16 (claude3, card #753; manager accepts on
merge, the user taps the gsu run). Narrows 0040 (which asked for
sudo logging, not for three copies). Part of #719,
wiki/plans/disk-under-70.md step 5.

## Context
Each sudo line is written three times: /var/log/sudo.log, syslog
(/var/log/secure) and the journal. Measured 2026-12-16 01:59 CST:
sudo.log +1.7 MB/min, secure +1.0 MB/min. #721 caps file sizes
(size 200M, rotate 7); this removes a duplicate.

## Options
1. `Defaults>claude2,...  !syslog` (runas match, as the card said).
   Covers sudo run AS a worker: the bulk lines. Chosen (manager
   review of PR 529).
2. `Defaults:claude,... !syslog` (invoking-user match). First draft.
   Rejected: the gsu audit (modules/claude/gsu-run/
   claude-sudo-window.sh, `journalctl SYSLOG_IDENTIFIER=sudo`, lines
   of the account `claude`) would see nothing, so every audit would
   say "no unplanned commands".
3. Global `Defaults !syslog`: also silences the human admin's lines
   and the audit. Rejected.
4. Narrow `log_subcmds`: saves less, weakens 0040. Rejected.
5. Leave it, rely on rotation (#721). Rejected.

## Choice
Option 1: `/etc/sudoers.d/claude-setup-no-syslog` with
`Defaults>claude2,claude3,claude4,claude5 !syslog`.
- Reason for `>`: the gsu audit reads the journal for lines of the
  window account. Runs AS root keep going to syslog and the journal.
- Never list `claude` or any account that opens gsu windows (the
  script refuses them, and root; a test covers it).
- The audit counts worker runs (#316); that count drops to 0 after
  this. sudo.log still has them.
- Kept: sudo.log (audit copy), the I/O logs (0040), auditd.
- Safety: refuses unless sudo already has a logfile; `visudo -cf`
  before moving in; mode 0440; `check` prints state; `undo` removes
  only its own file.
- Saving: at most the runas-worker share of 1.0 MB/min in secure (the all-lines figure). Not measurable by a worker (no journal access); an admin runs the grep -c from the PR. After gsu applies, re-measure /var/log/secure growth and record the real saving on #753.

## Limits
- Assumes the worker accounts are the main writers (they are the
  automated ones). Re-measure with claude-measure-disk after.
- `tools/audit-as-claude2` reads auditd, not syslog: unaffected.
  Any tool that greps secure or the journal for worker-run sudo
  lines must read sudo.log instead.

## Sources
- man sudoers (sudo 1.9.17p2, this machine): Default_Type
  (`Defaults:user` vs `Defaults>runasuser`), `syslog`, `logfile`.
- sudo.ws manual, https://www.sudo.ws/docs/man/sudoers.man/
- Community: Reddit not checked (no access; "Reddit: asked via
  broker" in the PR). GitHub/web: no project needed for one line.
