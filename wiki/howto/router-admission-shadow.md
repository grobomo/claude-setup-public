# How to read the router's RAM admission log (shadow mode, #660)
<!-- Index: Read the router RAM admission log, shadow mode (#660) -->

Phase B of #636. The router still starts workers by the static count. Each tick it also asks `admit()` (tools/route_admission.py) "would you allow one more start?" and appends the answer to `router-history.jsonl` (state dir), kind `admission-shadow`:

```
{"kind": "admission-shadow",
 "allow": true, "static_allow": true,
 "mode": "auto", "queued": 3,
 "running": 1, "reason": "ok: ...",
 "time": 1765800000, "warn": []}
```

Compare `allow` with `static_allow` over 24 h before enabling it: run `tools/report-admission-shadow` (see below). Enabling is not part of this change.

## Settings (env of the router)
- `ROUTE_MAX_RUNNING`: unset = `auto`. A number is pinned. `ROUTE_MAX_RUNNING=2` is the kill switch: admission always answers with the static count.
- `ROUTE_MAX_RUNNING_CAP`: ceiling of `auto`. Unset = the number of workers in the roster, min 1 (#816, decision 0085); set = that number. The `ROUTE_MAX_RUNNING=2` kill switch still wins. A start also needs at least one queued worker-ok card (#808).
- `ROUTE_ADMISSION_STATE`, `ROUTE_HISTORY`: state and log files (defaults in the state dir).

## Rules (all must hold to allow one more)
1. MemAvailable - 300 MB reserve - ramp-up charge >= estimate (450 MB, or the measured p95 peak if larger). A worker younger than 3 min is charged (estimate - its slice memory).
2. PSI memory full avg60 < 10, and swap-in rate < 200 pages per minute (#941: pswpin delta divided by minutes since the last sample).
3. 3 min since the last start.
4. After an OOM kill: running-1 for 30 min, then +1 per quiet hour.
5. The `user.slice` limit (memory.max - memory.current) leaves room.

No `/proc/pressure/memory` (kernel without `psi=1`, see lesson 638), cgroup v1 or a read error: the static count 2 and one warning line. The reference server has no PSI yet, so until `enable-kernel-psi.sh` (#649) runs, every row says `failsafe`.

OOM counts come from `measure()` of the #638 health check (`memory.events`, not `.local`), with its own state, so its deltas are not consumed.

## Report before enforce (#815)
`tools/report-admission-shadow [--hours N]` (default 24) reads the history (`ROUTE_HISTORY`, else the state dir) and prints, 38 columns wide: rows with allow/hold counts and top hold reasons; real starts the gate would have held (time, free MB: avail_mb of the newest memory-pressure row within 360 s before it (the check runs every 5 min), else ?); OOM kills (exit 137) and whether the newest shadow row before each said allow; and a verdict. Read-only.

- A real start = `running` rose between two consecutive shadow rows; the earlier row is the decision for it.
- OOM rows: the router writes kind `oom-kill` when a run ends with exit 137 (before #815 no row existed, so older windows show 0 OOMs).
- Verdict "READY to enforce" needs all of: rows exist; failsafe rows at most 5% (else the gate had no PSI or cgroup data); no OOM whose newest shadow row (within 10 min) said allow, or that has no such row; at least one real start; and holds on fewer than 20% of real starts.
- Why 20%: a hold only delays a card (it stays Queued), so some holds are the gate working. But more than one start in five delayed means the gate costs real throughput, and then the thresholds should be tuned first. 20% is a judgement call, not measured; change `MAX_HELD_PCT` in the tool when the data says otherwise.

## Tuning holds (#912)
`tools/report-admission-shadow --by-reason` adds a table of the held starts per rule (settle, ram, psi, swapin, learned ceiling, count) with the min and median free MB (newest memory-pressure row, as above). `--what-if settle=60,psi_max=15,reserve=200,estimate=400,swapin_max=300` replays the logged holds with other numbers and prints "held N/M starts". Only the rule that held a start is logged (the first that failed), so a start the what-if frees may meet a later rule: the freed count is an upper bound. "learned ceiling", "count", "no work" and "user slice" holds carry no number, so they never change. The ramp-up charge stays as logged. Run it on the router account's log; do not change a threshold in `tools/route_admission.py` before the table shows which rule holds starts that had free RAM.
