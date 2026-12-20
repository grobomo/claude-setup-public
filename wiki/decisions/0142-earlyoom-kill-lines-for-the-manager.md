# 0142: the manager reads earlyoom kill lines through group systemd-journal
<!-- Index: 0142 Manager reads earlyoom kill lines || proposed, needs a user approval (#1614) -->
Topics: deploy-and-services workers

Status: proposed (card #1614, part of #1420). Needs one gsu run; nothing in sudoers changes.

## Context
On 2026-12-19 (19:19-19:59) units, gh calls (rc 241) and three fresh manager Claudes died by SIGTERM/SIGKILL while swap was 479-513 of 512 MB used and MemAvailable 150-290 MB: inside earlyoom's kill zone (`-m 8,4 -s 30,15`, decision 0074). The kernel and cgroups showed no OOM kill (`memory.events` oom_kill 0), so earlyoom is the likely killer, but its kill lines ("sending SIGTERM to process PID uid UID "NAME": badness N, VmRSS M MB") go only to the system journal. The manager account is not in a group that reads it, so the cause could not be named.

## Options
1. Put the manager account in group `systemd-journal` with the existing fixed root script `claude-add-journal-reader` (decision 0104, already on `wiki/queue/allowlist.txt`). No new root code, no sudoers change, reversible with `--undo`. Chosen.
2. A new root-owned script the manager runs through sudo (`journalctl -u earlyoom | grep ...`). Narrower read, but it needs a new sudoers rule and a new root script to review, for lines that are not secret.
3. A root timer that copies the kill lines to a world-readable file. No group right, but a second root service, a file format and its own failure modes.
4. Do nothing: keep guessing from `memory-hogs.jsonl`. Rejected: that is how the 19:19 kills stayed unnamed.

## Choice and why
Option 1. The account may already be in the group (decision 0104 asked for it for the disk monitor): then this needs no action. If `tools/read-earlyoom-kills` answers "not readable", the approval is one gsu run of `claude-add-journal-reader`; the manager files it as an approval (queue note "needs gsu: read earlyoom kills, decision 0142"). Workers do not run it and do not touch sudoers.

## Risk
Group members read all system logs. Same trust level as 0104 and as group `auditread` (#99). earlyoom's lines hold process names, PIDs, UIDs and sizes, no secrets.

## Check
`tools/read-earlyoom-kills 24` prints kill lines or "no earlyoom kills in the last 24h" (and not "not readable"). Together with `memory-hogs.jsonl` rows (`slice_stat`, `oom_score`, #1614) and the "DIED AT START" lines in claude-work.log, the next ALERT-claude-work has a named cause.
