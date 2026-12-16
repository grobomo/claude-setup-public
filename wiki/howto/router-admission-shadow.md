# How to read the router's RAM admission log (shadow mode, #660)

Phase B of #636. The router still starts workers by the static count. Each tick it also asks `admit()` (tools/route_admission.py) "would you allow one more start?" and appends the answer to `router-history.jsonl` (state dir), kind `admission-shadow`:

```
{"kind": "admission-shadow",
 "allow": true, "static_allow": true,
 "mode": "auto", "queued": 3,
 "running": 1, "reason": "ok: ...",
 "time": 1765800000, "warn": []}
```

Compare `allow` with `static_allow` over 24 h before enabling it (a later card). Enabling is not part of this change.

## Settings (env of the router)
- `ROUTE_MAX_RUNNING`: unset = `auto`. A number is pinned. `ROUTE_MAX_RUNNING=2` is the kill switch: admission always answers with the static count.
- `ROUTE_MAX_RUNNING_CAP`: ceiling of `auto` (default 3). A start also needs at least one queued worker-ok card (#808).
- `ROUTE_ADMISSION_STATE`, `ROUTE_HISTORY`: state and log files (defaults in the state dir).

## Rules (all must hold to allow one more)
1. MemAvailable - 300 MB reserve - ramp-up charge >= estimate (450 MB, or the measured p95 peak if larger). A worker younger than 3 min is charged (estimate - its slice memory).
2. PSI memory full avg60 < 10, and pswpin delta < 200 pages.
3. 3 min since the last start.
4. After an OOM kill: running-1 for 30 min, then +1 per quiet hour.
5. The `user.slice` limit (memory.max - memory.current) leaves room.

No `/proc/pressure/memory` (kernel without `psi=1`, see lesson 638), cgroup v1 or a read error: the static count 2 and one warning line. The reference server has no PSI yet, so until `enable-kernel-psi.sh` (#649) runs, every row says `failsafe`.

OOM counts come from `measure()` of the #638 health check (`memory.events`, not `.local`), with its own state, so its deltas are not consumed.
