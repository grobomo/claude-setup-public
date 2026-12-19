# Plan: keep the root disk under 70% (#719)
<!-- Index: Disk under 70% (#719) || reviewed; monitor to a worker, root steps need gsu -->

Status: building: step 11 left (cold storage, waits on the backup server). Steps 1-10 built 2026-12-15..16 (#719).

## Why

On 2026-12-15 `/` (29G) was 83% full (25G used). The goal is
under 70% (about 20.3G used), with a warning before it gets bad.

## What fills it (measured 2026-12-15, `du`/`ls -la`)

| Path | Size |
| --- | --- |
| /var/log/sudo.log | 1.5G |
| /var/log/secure | 1.0G |
| journal | 0.9G |
| ~claude podman | 2.9G |
| /tmp, /var/tmp | 2.0G |
| /var/log/sudo-io | unknown |
| worker homes | unknown |

Root cause: decision 0040 turned on `log_subcmds` and
`log_output` for the worker accounts. Every child command a
worker session runs (grep, git, ...) is now a sudo log line,
about 40 lines a second (journal count over 10 min). sudo.log
has no logrotate rule; secure rotates weekly only, so it grew
from 50M to 1.0G in two days.

Already done (no root needed): removed 42 old session scratch
dirs of mine (about 0.7G), `podman image prune` (freed little).
Now 81%.

## Steps

Fixes from the plan review (fresh subagent, 2026-12-15) are
folded in. `/`, /home, /var and /tmp are one filesystem.

1. Measure (gsu, read-only): `du -sh` of /var/log/*,
   /var/log/sudo-io, /var/log/audit, /home/*,
   /var/lib/systemd/coredump, /var/cache/dnf. Fills in the
   unknown rows before anything else is chosen.
2. Rotate sudo.log (gsu): no rsyslog rule writes it
   (/etc/rsyslog.d is empty), so sudo writes it itself (a
   sudoers `logfile`, CIS rule sudo_custom_logfile). New
   `/etc/logrotate.d/claude-setup-sudo`: `size 200M`,
   `rotate 7`, `compress`, `missingok`, `notifempty`,
   `create 0600 root root`. Check the SELinux label after.
3. Rotate secure (gsu): it is already in
   `/etc/logrotate.d/rsyslog`; a second stanza is an error. Add
   a drop-in that moves secure into its own stanza (same
   options + rsyslog reload), and edit the rsyslog stanza
   (a %config file: log it, check `rpm -V rsyslog`).
4. Run logrotate hourly (gsu): `logrotate.timer` drop-in with
   `OnCalendar=hourly`, so `size 200M` is a real cap (about
   0.7G a day per file). Test: `logrotate -d FILE`, then
   `logrotate -f FILE` on the one file only, never bare `-f`
   (forces every config). Check free space first.
5. Stop the triple copy (gsu, sudo config, needs the user's
   yes): each sudo line lands in sudo.log, secure and the
   journal. Keep sudo.log (the audit copy) and stop sudo's
   syslog copy (`Defaults !syslog` for the worker accounts),
   or narrow `log_subcmds` to chosen commands. Either needs a
   new decision record that narrows 0040.
6. sudo-io retention (gsu, needs the user's yes): delete
   session logs older than 30 days, daily root timer.
   Deleting audit data is irreversible.
7. tmpfiles.d age rule for /tmp and /var/tmp: 10 days.
8. Disk monitor (no root): user timer, every 15 min, one
   `df /`. Card at 70%, urgent at 80%, critical at 90%; re-arm
   only after it drops below 65% (no repeat cards). Also
   writes a journal line, in case the post fails.
9. Cleanup timer (no root, separate from the monitor): delete
   my session scratch dirs older than 2 days, gzip Claude
   transcripts (`~/.claude/projects/**/*.jsonl`) older than 2
   days (about 5x smaller; readers take `.jsonl.gz`), purge
   `~/.cache/pip` when over 50 MB (#1045); weekly
   `podman image prune`. At 90% the monitor also starts this
   cleanup once per arming.
10. Journal: capped at 1G (modules/hardening/logging). Lower
   to 500M only if step 1 says we need it.

Expected gain: about 2.3G from steps 2-4 (compression to
check on first run), 0.7G already freed, the rest from step 1
findings and 5-7. Reaching 70% needs about 3G more.

## Retention (the user, #719, 2026-12-15)

The user wants old logs compressed and kept 90 days on
the server, then 6 months in cold storage off the server
(a backup server comes later).

- Steps 2-3 use `dateext`, `maxage 90`, a high `rotate`
  count, and xz (`compresscmd /usr/bin/xz`, `compressext
  .xz`; xz is installed, zstd is not). Step 6 keeps 90
  days, not 30. The user's request is the yes for deleting
  logs past 90 days.
- Ratio measured on my own journal (3.6M sample, not
  sudo.log): gzip 11x, xz 22x. Re-measure on sudo.log in
  step 1.
- Budget at 0.7G a day per file and 22x: two files keep
  5.8G for 90 days, too much for 70%. One file (step 5)
  keeps 2.9G. So 90 days needs step 5.
- The step 8 monitor also reports the archive size, so a
  wrong estimate shows up early.
- 11. Cold storage (waits on the backup server): a daily
  root timer copies new .xz archives to the backup host
  over ssh, to an account that can only add files. The
  backup host deletes after 180 days. The server deletes
  only archives the backup has confirmed, or ones older
  than 90 days.

## Tests

- Steps 2-4: `logrotate -d` lists both files once, no
  "duplicate log entry"; after the forced run,
  `ls -la /var/log/sudo.log*` shows a .gz file.
- Step 8: run the checker with a fake threshold (10%): one
  card; run again: still one card.
- Done when `df /` stays under 70% for 7 days.

## Approvals for the user

Steps 1-7 run as root, so they go to "Pending approval"
as gsu plans. Steps 5 and 6 change the audit trail.

## Phases

Steps 1-10 are built; the planner has nothing left here. Step 11 (cold storage) is left out: it waits on the backup server.

1. Measure the disk (built: #719)
2. Rotate sudo.log (built: #719)
3. Rotate secure (built: #719)
4. Run logrotate hourly (built: #719)
5. Stop the triple copy of sudo lines (built: #719)
6. sudo-io retention (built: #719)
7. tmpfiles.d age rule for /tmp and /var/tmp (built: #719)
8. Disk monitor (built: #719)
9. Cleanup timer (built: #719)
10. Journal cap (built: #719)
