# 0100: CPU load follows Claude sessions; no more workers here
<!-- Index: 0100: CPU load follows sessions || accepted -->

Status: accepted

## Context
#735: health check cpu-load (limit 2 per CPU, 2 CPUs) failed
often. 24 h of samples (tools/summarize-cpu-load, 96 rows,
2026-12-16 13:11 to 2026-12-17 12:56 UTC), % of samples over:
- 1 Claude session: 28%
- 2: 34%, 3: 59%, 4: 72%
- tests running: 65%; no tests: 46%
Peaks (26-30) match swap full (512/512 MB) and shellcheck
using 650-714 MB (#1048).

## Options
- A. Raise the limit (hides the signal).
- B. Keep the limit; fix the memory spikes (#1048); add no
  more worker sessions on this host; new workers go to VPS2.
- C. Fewer workers here.

## Choice
B.

## Why
Load rises with each concurrent session, and the worst peaks
are swap thrash, not CPU work. Tests already take one
machine-wide lock. Cutting workers here would cost
throughput (priority 1); the memory cap fixes the peaks.
Revisit after #1048 merges: if >50% of samples with 4
sessions stay over, move one worker to VPS2.
