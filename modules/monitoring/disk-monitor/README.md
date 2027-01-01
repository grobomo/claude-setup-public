# disk-monitor

Keeps an eye on the root disk and clears the junk Claude leaves behind (#720, steps 8 and 9 of the plan `wiki/plans/disk-under-70.md` (PR #507, part of #719)). No root: all jobs run from `cleanups.timer` (module `modules/monitoring/cleanups`).

- `check-disk-usage`, every 15 min: a card at 70/80/90%.
- `clean-claude-scratch`, daily: old session scratch dirs.
- `prune-podman-images`, weekly: dangling images.

## Parts
- `check-disk-usage.py`: posts a card at 70/80/90% full, and when the disk was full between runs.
- `clean-claude-scratch.py`: deletes old session scratch dirs, gzips old transcripts, purges the pip cache.
- `snapshot-disk-fill.py`: writes a snapshot file when the disk is at 90% or more.
- `add-journal-reader.sh`: root step that adds the timer's account to group `systemd-journal` (#1101).
- `tests/`: tests for the checks, cleanups and installers.

## Disk monitor: check-disk-usage.py
One `df -P /` per run. Levels: 70% warn, 80% urgent, 90% critical. A board card is posted (`tools/board add Queued`, speaker `L4 disk-monitor`) only when the level goes up: "vps1 disk at 72%", "Urgent: vps1 disk at 83%" (label P1), "Critical: vps1 disk at 91%" (label P1). The server name comes from env SERVER_LABEL or the first line of `~/.config/claude-setup/server-label` (untracked), default `vps1` (#4675; test: `tests/test_server_labels.sh`). The level is kept in `~/.local/state/claude-setup/disk-monitor.json` and drops back to 0 ("re-armed") only below 65%, so a disk that hovers near 70% gives one card, not one every 15 minutes. A failed post keeps the old level: the next run tries again.

Closed card at critical (#4086, RCA 0045): a critical card closed while the disk stays critical no longer ends the alarm. The state file keeps `card`, the number of the last card posted. At level 3 with use still at or above `--critical`, each run asks `tools/board is-open N`: closed posts one new critical card; open or a failed check posts nothing. A state file with no `card` key posts one card, which records its number. Test: `tests/test_disk_alarm_closed_card.sh`.

Deleted-but-open files (#4074): space stays used while a process holds a deleted file open. At or above `--warn` the journal line and the card body add the top 5 holders ("held deleted: 1.2G pid 42 python3 /tmp/x"), read from `/proc/*/fd` links ending in " (deleted)" (no lsof; unreadable pids are skipped). Read-only: stopping the process stays a manager step. Test: `tests/test_disk_alarm_deleted_holders.py`.

The card lists the 5 biggest readable dirs (`du -xk -d 2 /`, about 5 s here; parents and children both appear, e.g. `/var` and `/var/log`). This account cannot read every dir, so sizes are a floor. Usernames are masked (own home `~`, others `/home/USER`) because cards live on GitHub. The card and the journal line also give the total size of `/var/log/*.xz` (top level only; `xz n/a` if unreadable), to watch the 90-day archive budget of about 2.9G (#727).

Every run writes one journal line, also when the post fails:
```
disk / 81% level 0->2 (card posted)
disk / 81% level 2->2 (no card)
disk / 63% level 2->0 (re-armed)
```

Growth (#755): each run also saves a sample (time, used KB) in the state file (last 24 h, at most 200). Rate = growth over the last 6 h of samples (needs at least 1 h of data), in MB/h; time to full = free space / rate. The journal line and card body say "growing 120 MB/h, full in about 8 h", "not growing" (steady or shrinking, no estimate) or "growth n/a" (under 1 h of data). If the estimate is under 24 h and use is at least the re-arm level (65%), the card is urgent (P1) even below 80%; levels and re-arm work as before, so no repeat cards. Old state files (`{level,pct}`) load with no samples.
```
disk / 67% level 1->2 (card posted)
growing 2930 MB/h, full in about
17 h, xz 1.2G
```

Jumps (#1096): one big step must not read as a steady rate (on 2026-12-17 a single +3.4 GB step gave "growing 585 MB/h, full in about 3 h" on a flat disk). A step is a change between two neighbour samples of over 1 GB that is also over 5 times the median rate of all neighbour pairs in the 6 h window. Steps are named and left out of the rate:
```
jumped +3.4 GB between 03:45 and
04:15; otherwise growing 48 MB/h,
full in about 1019 h
```
Why "5x the median" and not only "over 1 GB": steady growth of 5 GB/h is 1.25 GB per 15 min; every interval would look like a jump and the real trend would vanish. All-alike steps are a trend. Why not a fit over all samples (least squares, Theil-Sen): a level shift in the middle of the window drags both; removing the step is simpler to explain on a card. Needs at least 3 neighbour pairs to call anything a jump.

Disk was full (#1096): a disk that fills and frees again between two 15-min samples is invisible to `df` (on 2026-12-17 `/` was full for about 30 s at 04:00; samples at 03:45 and 04:15 said 24.0 and 27.4 GB). The programs that hit it log "No space left on device" (errno 28, ENOSPC). So each run also reads the journal since the last run (first run: 15 min; at most 24 h), system and user journal separately, and counts lines with "No space left on device", "ENOSPC" or "Errno 28". If any, the journal line ends with
```
/ was full at 04:00 (12 errors,
units: a.service, b.service)
(card posted)
```
and a card "Critical: / was full at 04:00" (label P1) is posted, whatever the current %; then no new "was full" card for 6 h (the line still says it). A failed post scans the same window again on the next run. Units are the `_SYSTEMD_UNIT`, `_SYSTEMD_USER_UNIT` or `SYSLOG_IDENTIFIER` of the lines (first 5). Times are server local time.

Journal access: an account outside group `systemd-journal` cannot read the system journal (`journalctl --system` exits 1: "No journal files were opened due to insufficient permissions"). Then the line ends with `system journal not readable` and only the user journal counts. Check with `id`; the fix is the root script `add-journal-reader.sh` (installed as `/usr/local/sbin/claude-add-journal-reader`, run through the approval queue; `--undo` reverses it). It adds the gsu PLANUSER account (the one running this timer) to `systemd-journal` (`man systemd-journald`, section "Access Control"; decision 0104).

Options (for tests or another disk): `--path`, `--warn`, `--urgent`, `--critical`, `--rearm`, `--state`.

Master log (#2908, #4027): a level rise writes `resource.disk` (level 1) or `resource.disk_full` (level 4) to `tools/master-log`. When use falls below `--rearm` and the old level was above 0, one `resource.disk_cleared` line at level 1 follows; none if the level was already 0. Best effort: a missing or failing master-log changes nothing.

Note: on first install at 81% it posts one urgent card right away. That is intended.

## Cleanup: clean-claude-scratch.py
Claude Code keeps one scratch dir per session in `/tmp/claude-UID/PROJECT/SESSION-ID` and never removes it (42 of them held about 0.7G, #719). Deletes a dir only when all hold:
- exactly two levels below `/tmp/claude-UID`, name is a UUID, owned by this account;
- no symlink at either level (nothing outside the base is touched);
- the newest file inside is older than 2 days (`--days`, at least 1);
- its session is not running (`~/.claude/sessions/PID.json` with that `sessionId` and a live PID).

`--dry-run` lists what it would delete and deletes nothing. Last line: `scratch: N deleted, M MB`.

Also, in the same daily run (#1045):
- Transcripts: each `~/.claude/projects/**/*.jsonl` not modified for 2 days (`--days`) becomes `X.jsonl.gz` (same mtime) and `X.jsonl` is removed. Skipped: symlinks, files owned by someone else, files open by any process, and any file whose `.gz` already exists (never overwritten). The copy is written to `.gz.tmp` first and dropped if the original changed meanwhile. Line: `transcripts: N gzipped, A MB -> B MB`. Readers of these files take both forms: `report-claude-usage.py`, `write-session-state.py`, `tools/report-subagent-models`, `compare-claude-runs` (test: `tests/test_transcript_readers_gz.sh`). `write-task-line-from-transcript.py` only reads a live transcript (under 15 min old), which is never gzipped. Plain `gzip -dc X.jsonl.gz` reads one by hand.
- Pip cache: `python3 -m pip cache purge` when `~/.cache/pip` is over 50 MB (`--pip-mb`; `--pip-cache`, `--pip-cmd` for tests). Line: `pip cache: N MB purged` (or `kept`, `would purge`, `purge failed`).
- Tests for these: `tests/test_disk_monitor.sh` (old transcripts gzipped; fresh, symlinked, open and already-gz ones not; pip purge; cleanup start once per arming) and `tests/test_transcript_readers_gz.sh` (each reader gives the same result on plain and gzipped files).
- At the critical level (90%) `check-disk-usage.py` also runs `clean-claude-scratch.py` (`/usr/bin/python3 -I`, like the cleanups job, timeout 240 s, #2631; the old unit is gone, #2618), once per arming (state key `cleaned`, cleared at re-arm; a failed start is retried).

## Podman: prune-podman-images
`podman image prune -f`: removes dangling (untagged) images of this account only; tagged images and containers stay (`man podman-image-prune`).

## Fill snapshot: snapshot-disk-fill.py (#1198)
The 15-min samples miss a disk that fills and frees between runs, and /tmp is on /. `cleanups.timer` runs `snapshot-disk-fill.py` every minute (one cheap `df`). At 90% or more, and at most once per 10 min, it writes `~/.local/state/claude-setup/disk-snapshots/snapshot-DATE-TIME.txt` (newest 20 kept): the 15 biggest entries under /tmp, /var/tmp and each /home/*/.cache (`du -x`), then the 15 biggest entries of the running user's own home at depth 2, minus ~/.cache (#2450), then the 10 biggest open files with pid and process name. Only readable paths and processes show; no root needed. Read it with `ls -t DIR | head -1` then `cat`: a big dir or open file names the culprit. A "was full" card (ENOSPC) names the newest snapshot, or says none was saved. Each snapshot also has `unaccounted: N MB` = df used minus the readable `du -xs /`: what this account could not see (#1221). Workers are other Linux users, so their private /tmp and processes are hidden from the manager: each account runs the snapshot from its own `cleanups.timer`. The "was full" card names the newest snapshot of every account whose dir the manager can read (a home that is not traversable is skipped; open it with `chmod o+x` on the home or the state dirs). The old per-account unit files and installer were deleted (#3326).

## Install (user timers, no root)
Since #1861 the four disk jobs run from ONE timer, `cleanups.timer` (module `modules/monitoring/cleanups`, also runs archive-done-cards and log-memory-hogs). It fires every minute under one flock; each job keeps its old cadence (snapshot 1 min, check 15 min, scratch daily, podman weekly). `install-continuous-work.sh install` installs it. Their old per-job unit files were deleted (#2618); `install-continuous-work.sh` disables any still installed (`retired-units.d`).
Check:
```
systemctl --user list-timers cleanups
J="journalctl --user -n 5 -u"
$J cleanups
M=modules/monitoring/disk-monitor
P=$M/clean-claude-scratch.py
python3 $P --dry-run
```
`board` needs `gh` on PATH: the service sets `Environment=PATH=%h/.local/bin:...` (#531).

## Undo
```
S="systemctl --user disable --now"
$S cleanups.timer
D=~/.local/state/claude-setup
rm -r $D/cleanups
rm $D/disk-monitor.json
```
