# How to find what grows / (manager host, #2051)
<!-- Index: How to find what grows / on the manager host (#2051) || finding 2026-12-22 and the root command -->

Measured 2026-12-22 01:40-02:05 CST on the manager host only, as worker claude3 (no root, no other home readable).

## Finding
- `df /`: 24.7 GB used, 5.6 GB free (82%). The monitor says +120-140 MB/h.
- Readable by a worker: 8.4 GB of the 24.7 GB. The other ~16 GB sits where a worker cannot read: /home/claude, claude2, claude4 (mode 0710), /var/log/sudo-io, /var/log/audit, root podman.
- My account (claude3): 2.1 GB, of which containers 1.5 GB, caches 0.25 GB, transcripts 0.2 GB. Not the grower (cleanups already prune them).
- /tmp: 2.5 GB, static since 12-17 to 12-21 (three read-only `tmp.*` trees of claude3, 2.4 GB). Not growing; owner-only cleanup, see below.
- /var/log/sudo.log: +1.45 MB/min = 87 MB/h gross (346 MB to 348 MB in 60 s). Rotation (size 200M, hourly) holds it at about 350 MB plus 7 gz files, so it is capped: not net growth.
- Journal 1.0 GB, capped at 1G. Not it.
- Top suspect (unmeasurable by a worker): /var/log/sudo-io. Decision 0080 keeps sessions 90 days and says "no disk gain until about 2027-03-10". The sudo line rate is about 40/s, each worker command is a session dir. If it holds about 100 MB/h it explains the growth, and 90 days would be ~200 GB, far more than the disk.

## Manager: confirm (read-only, via gsu)
Plan lines (each under 38 chars):
```
claude-measure-disk claude
du -xm -d1 /var/log/sudo-io
du -xm -d1 /home/claude2
du -xm -d1 /home/claude4
du -xm -d1 /var/log/audit
```
Read `/var/log/claude-disk/measure.txt` afterwards. If sudo-io is the grower, a new decision must shorten retention (0080 says N may change if too big): e.g. 3 days, `claude-prune-sudo-io-logs run --days 3` is refused (N must be 30..3650), so the script limit changes too. That is a security-boundary change (audit data): the user decides.

## Stale /tmp trees (claude3, 2.4 GB)
`tmp.F061rnsAqK`, `tmp.v7ka4fi62P`, `tmp.MiGTv02MtU` look like old test fixtures (a fake root with boot, home, sbin; read-only modes). A worker run does not delete outside its clone, so they stay. If the tmpfiles 10-day rule skips read-only trees was not verified. The manager can run `chmod -R u+w` then `rm -r` on them as claude3 for 2.4 GB.
