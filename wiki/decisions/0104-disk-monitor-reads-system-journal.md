# 0104: disk monitor reads the system journal (group systemd-journal)
<!-- Index: 0104 Disk monitor reads the system journal -->

Status: proposed (card #1101, follow-up of #1096 / #852). Applied by the user with one gsu run of `claude-add-journal-reader`.

## Context
The disk monitor (`check-disk-usage.py`, a user timer of the manager account) searches the journal for "No space left on device" to catch a disk that fills and frees between two samples (#1096). On 2026-12-17 the programs that hit ENOSPC were system services, which log to the system journal. The account is not in group `systemd-journal`, so `journalctl --system` fails and every disk line says `system journal not readable`: those errors are missed.

## Options
1. Add the account to group `systemd-journal`. The documented way to let a user read all journal files (`man systemd-journald`, section "Access Control"). One command, reversible (`--undo`). Chosen.
2. A root helper timer that greps the system journal and writes a result file the monitor reads. No new group rights, but a second root service, a file format and its own failure modes, for the same information.
3. Skip: keep searching only the user journal. Free, but misses exactly the case #1096 was built for.

## Choice and why
Option 1, through a fixed root script `modules/monitoring/disk-monitor/add-journal-reader.sh` installed as `/usr/local/sbin/claude-add-journal-reader` and allowlisted in `wiki/queue/allowlist.txt`. The script takes no account name: it uses `PLANUSER=` from gsu's root-owned `/etc/claude-sudo-window.conf` (as `claude-add-gsu-workers` does), refuses root and unknown accounts, is idempotent, and `--undo` removes the group again.

## Risk
Members of `systemd-journal` read all system logs, which may hold other services' messages (no secrets are logged by design, but logs can leak them). This is the same trust level the account already has through group `auditread` (audit log, #99), and the account can already run root steps through the approval queue. Group membership is read when a process starts, so the timer's service picks it up on its next start; nothing else changes.

## Check
After the gsu run, the next disk check line in the journal no longer ends with `system journal not readable`.
