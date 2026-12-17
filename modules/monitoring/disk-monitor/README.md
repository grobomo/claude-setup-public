# disk-monitor

Keeps an eye on the root disk and clears the junk Claude leaves behind (#720, steps 8 and 9 of the plan `wiki/plans/disk-under-70.md` (PR #507, part of #719)). No root: three user timers.

- `check-disk-usage`, every 15 min: a card at 70/80/90%.
- `clean-claude-scratch`, daily: old session scratch dirs.
- `prune-podman-images`, weekly: dangling images.

## Disk monitor: check-disk-usage.py
One `df -P /` per run. Levels: 70% warn, 80% urgent, 90% critical. A board card is posted (`tools/board add Queued`, speaker `L4 disk-monitor`) only when the level goes up: "Disk at 72%", "Urgent: Disk at 83%" (label P1), "Critical: Disk at 91%" (label P1). The level is kept in `~/.local/state/claude-setup/disk-monitor.json` and drops back to 0 ("re-armed") only below 65%, so a disk that hovers near 70% gives one card, not one every 15 minutes. A failed post keeps the old level: the next run tries again.

The card lists the 5 biggest readable dirs (`du -xk -d 2 /`, about 5 s here; parents and children both appear, e.g. `/var` and `/var/log`). This account cannot read every dir, so sizes are a floor. Usernames are masked (own home `~`, others `/home/USER`) because cards live on GitHub. The card and the journal line also give the total size of `/var/log/*.xz` (top level only; `xz n/a` if unreadable), to watch the 90-day archive budget of about 2.9G (#727).

Every run writes one journal line, also when the post fails:
```
disk / 81% level 0->2 (card posted)
disk / 81% level 2->2 (no card)
disk / 63% level 2->0 (re-armed)
```

Growth (#755): each run also saves a sample (time, used KB) in the state file (last 24 h, at most 200). Rate = growth over the last 6 h of samples (needs at least 1 h of data), in MB/h; time to full = free space / rate. The journal line and card body say "growing 120 MB/h, full in about 8 h", "not growing" (steady or shrinking, no estimate) or "growth n/a" (under 1 h of data). If the estimate is under 24 h and use is at least the re-arm level (65%), the card is urgent (P1) even below 80%; levels and re-arm work as before, so no repeat cards. Old state files (`{level,pct}`) load with no samples.
```
disk / 67% level 1->2 (card posted) growing 2930 MB/h, full in about 17 h, xz 1.2G
```

Options (for tests or another disk): `--path`, `--warn`, `--urgent`, `--critical`, `--rearm`, `--state`.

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
- At the critical level (90%) `check-disk-usage.py` also starts `clean-claude-scratch.service` (`systemctl --user start --no-block`), once per arming (state key `cleaned`, cleared at re-arm; a failed start is retried).

## Podman: prune-podman-images
`podman image prune -f`: removes dangling (untagged) images of this account only; tagged images and containers stay (`man podman-image-prune`).

## Install (user timers, no root)
Run as the account whose disk junk it should clean (the manager).
```
cd ~/claude-setup
M=modules/monitoring/disk-monitor
U=~/.config/systemd/user
A=check-disk-usage
B=clean-claude-scratch
C=prune-podman-images
cp $M/*.service $M/*.timer $U/
systemctl --user daemon-reload
S="systemctl --user enable --now"
$S $A.timer $B.timer $C.timer
```
Check:
```
systemctl --user list-timers
J="journalctl --user -n 3 -u"
$J check-disk-usage
$J clean-claude-scratch
P=$M/clean-claude-scratch.py
python3 $P --dry-run
```
`board` needs `gh` on PATH: the service sets `Environment=PATH=%h/.local/bin:...` (#531).

## Undo
```
U=~/.config/systemd/user
A=check-disk-usage
B=clean-claude-scratch
C=prune-podman-images
S="systemctl --user disable --now"
$S $A.timer $B.timer $C.timer
rm $U/$A.* $U/$B.* $U/$C.*
D=~/.local/state/claude-setup
rm $D/disk-monitor.json
```

## Test
`sh modules/monitoring/disk-monitor/tests/test_disk_monitor.sh` (fake df, du and card command; a temp scratch tree): threshold 10% -> one card, second run -> still one, below re-arm -> re-armed, levels, failed post retried, masking; cleanup dry-run lists only old dirs and skips new, running, non-UUID and symlinked ones. Also run by `tools/run-local-tests`.
