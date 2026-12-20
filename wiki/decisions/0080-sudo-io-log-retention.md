# 0080: sudo I/O logs are kept 90 days, then deleted (#754)
<!-- Index: 0080: sudo I/O logs kept 90 days, then deleted (#754) || proposed -->

Status: proposed (worker claude2, 2026-12-16). The user's tap on the gsu plan `wiki/queue/754.steps` accepts it. Narrows 0040: the I/O logs it turned on are no longer kept forever.

## Context
Decision 0040 set `log_output, log_subcmds` for the worker accounts, so every session writes a dir under /var/log/sudo-io. Nothing deletes them, and the root disk reached 90% (#749). Plan `wiki/plans/disk-under-70.md` step 6. The card said 30 days, but the plan's "Retention" section records the user asking (#719, 2026-12-15) for logs to be kept 90 days on the server ("Step 6 keeps 90 days, not 30"). The user's words win over the card.

## Options
1. Keep everything: the disk fills again.
2. `maxseq` in sudoers: sudo wraps the sequence number and overwrites old sessions. Count-based, so the time covered changes with how busy the workers are; overwrite happens silently, at session start.
3. A daily root timer deletes sessions older than N days (age of the `timing` file). Predictable, has a dry run, easy to undo (the timer, not the deletes).
4. sudo_logsrvd (a central log server): no age retention either, and a new service to run.

## Choice
Option 3, N = 90. Script `modules/system/maintenance/prune-sudo-io-logs.sh`; a dry run comes first in the same gsu plan. Logs older than 90 days are lost for good: cold storage (plan step 11) does not exist yet. When the backup server comes, copy before delete.

## Limits
- No disk gain until about 2027-03-10: 0040 dates from 2026-12-10, so nothing is older than 90 days yet. The step 1 measure shows how big /var/log/sudo-io is meanwhile; if it is too big for 90 days, a new record changes N.
- A session idle for over 90 days (timing not written) would be deleted while open. Unlikely for worker sessions.

## Sources
- sudoers(5) on this machine (sudo-1.9.17): `iolog_dir` (default /var/log/sudo-io), `iolog_file` (default `%{seq}`), `maxseq`.
- https://www.sudo.ws/docs/man/sudoers.man/ "I/O LOG FILES": each session is a dir with `log`, `log.json`, `timing`, `ttyout`...; "traditional log rotation utilities cannot be used to limit the number of I/O logs"; suggests `maxseq`.
- https://www.sudo.ws/docs/man/sudo_logsrvd.conf.man/: the `[iolog]` section has no expiry or retention key.
- sudo-users mailing list (maintainer): no built-in rotation; removing old I/O logs by age "shouldn't cause any problems"; use `maxseq` to cap the count. https://sudo.ws/pipermail/sudo-users/2012-April/004968.html , https://sudo.ws/pipermail/sudo-users/2024-June/006608.html
- Community: Reddit asked via broker (see PR). Web search "sudo-io retention github": no existing tool, only generic `find -mtime -delete` gists.
