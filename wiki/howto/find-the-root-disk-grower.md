# How to find what grows / (manager host, #2051)
<!-- Index: How to find what grows / on the manager host (#2051) || finding 2026-12-22 and the root command -->

Measured 2026-12-22 01:40-02:05 CST on the manager host only, as a worker (no root, no other home readable).

## Finding
- `df /`: 24.7 GB used, 5.6 GB free (82%). The monitor says +120-140 MB/h.
- Readable by a worker: 8.4 GB of the 24.7 GB. The other ~16 GB sits where a worker cannot read: the other worker homes (mode 0710), /var/log/sudo-io, /var/log/audit, root podman.
- My own account: 2.1 GB, of which containers 1.5 GB, caches 0.25 GB, transcripts 0.2 GB. Not the grower (cleanups already prune them).
- /tmp: 2.5 GB, static since 12-17 to 12-21 (three read-only `tmp.*` trees of one worker, 2.4 GB). Not growing; owner-only cleanup, see below.
- /var/log/sudo.log: +1.45 MB/min = 87 MB/h gross (346 MB to 348 MB in 60 s). Rotation (size 200M, hourly) holds it at about 350 MB plus 7 gz files, so it is capped: not net growth.
- Journal 1.0 GB, capped at 1G. Not it.
- Snapshot from 2026-12-22T20:05Z (root measure, `du -sh`): / is 87% (25G of 29G). Manager home: 5.6G. Worker home 1: 7.0G. Worker home 2: 3.2G. Worker home 3: 1.8G. /tmp: 3.1G. /var/log/journal: 1.1G. /var/log/sudo-io: 165M. /var/tmp: 51M. /var/log/audit: 35M.
- So the homes (17.6G together, the manager's included) and /tmp are the big ones. sudo-io is small, so it is not the top suspect (the earlier guess, from the sudo line rate, was wrong).
- Next check: `du` one level deep inside the homes (the card #2356 measure), to see which folders in each home grow.

## Manager: confirm (read-only, via gsu)
Plan lines (each under 38 chars):
```
claude-measure-disk
du -xm -d1 /var/log/sudo-io
du -xm -d1 WORKER_HOME_1
du -xm -d1 WORKER_HOME_2
du -xm -d1 /var/log/audit
```
Read `/var/log/claude-disk/measure.txt` afterwards. If sudo-io were the grower, a new decision must shorten retention (0080 says N may change if too big): e.g. 3 days, `claude-prune-sudo-io-logs run --days 3` is refused (N must be 30..3650), so the script limit changes too. That is a security-boundary change (audit data): the user decides.

## Stale /tmp trees (one worker, 2.4 GB)
`tmp.F061rnsAqK`, `tmp.v7ka4fi62P`, `tmp.MiGTv02MtU` look like old test fixtures (a fake root with boot, home, sbin; read-only modes). A worker run does not delete outside its clone, so they stay. If the tmpfiles 10-day rule skips read-only trees was not verified. The manager can run `chmod -R u+w` then `rm -r` on them as that worker for 2.4 GB.
