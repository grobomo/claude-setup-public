# Plan: log who reads token files (#99)
<!-- Index: Log who reads token files (#99) -->

Status: building: one step left (S). Built 2026-12-09: rules script, audit rules live (gsu 23:30, test read found), digest line "token reads by others" (tests 16-20). Left: account `claude` is not in wheel, so it cannot read /var/log/audit (root:wheel 0750) and its digest says "could not read" until a reader group is added (asked on #99).
Started: user said "yes, write plan" on claude-comms#99.
Follows wiki/plans/token-inventory.md.

## Goal
Know when anyone other than the owner reads or changes a token
file (Claude login, gh, SSH keys, comms-app token). The owner
reads them all the time (every API call), so owner reads are
NOT logged: too noisy, and they say nothing new.

## Design
1. Rules come from the inventory (one source of truth): a new
   script `make-token-audit-rules.py` reads the `cred` rows and
   prints one rule pair per file:
       -a always,exit -F arch=b64 -F path=P -F perm=r
          -F uid!=OWNER -k tokenread
       -a always,exit -F arch=b64 -F path=P -F perm=wa
          -k tokenwrite
   Syntax: auditctl(8), audit.rules(7) (path + perm, not -w).
2. Install: a gsu plan pins the made file (`gsu-file`, v9) and
   copies it to /etc/audit/rules.d/55-claude-token-reads.rules,
   then `augenrules --load`.
3. Report: the daily security digest gets a "token reads by
   others" line (ausearch -k tokenread, count + programs).
   0 is the normal value.

## Tests
- make-token-audit-rules: rules per cred row, ignore rows
  skipped, paths with spaces refused; break test.
- After install (in the gsu plan): `auditctl -l` lists
  tokenread; root `cat` of one token file, then
  `ausearch -k tokenread` finds it (proves the rule fires).
- Digest: fake ausearch output -> count line; break test.

## Gotchas (from memory, check at install)
- path= rules need the file to exist when rules load; a file
  added later needs a re-run (the token checker can flag it).
- Files replaced by rename (atomic write) keep the watch,
  because the kernel watches the parent dir by name. Verify
  with the Claude login file after a token refresh.

## Phases (each one worker-ok card, in this order)

1. Rules script and audit rules (built: #99, 2026-12-09, run by gsu).
2. Digest line "token reads by others" with tests 16-20 (built: #99, 2026-12-09).

Not in this list: the last step (a reader group so account `claude` can read /var/log/audit) needs a gsu window and a decision, so it is not a worker card.

## Needs
One gsu window (no new sudo rights). Undo: remove the rules
file, `augenrules --load`.
