# Lesson: a sampling monitor misses what happens between samples; read the event log too, and do not turn one jump into a rate (#1096)

On 2026-12-17 `/` hit 100% around 04:00 (journal "No space left on device" for about 30 s, several services), but the 15-min `df` samples said 24.0 GB at 03:45 and 27.4 GB at 04:15. No alarm said "the disk was full": the spike filled and freed between two samples. Later the same monitor said "growing 585 MB/h, full in about 3 h" on a flat disk, because the rate was (newest - oldest in 6 h) / hours and one +3.4 GB step sat inside the window.

Two fixes, both general:
- Gauges (disk %, memory) are samples; errors are events. A sampled gauge cannot see a short peak, but the programs that hit it log an error. So each run also searches the journal since the last run for ENOSPC (Errno 28) and alarms on that, whatever the current %.
- A rate from two end points is ruined by one step. Find steps first (a delta over 1 GB and over 5x the median rate between neighbour samples), report them on their own ("jumped +3.4 GB between 03:45 and 04:15"), and take the rate from what is left. The "5x the median" part matters: with only "over 1 GB", steady fast growth of 5 GB/h (1.25 GB per 15 min) would look like a chain of jumps and hide the real trend.

Also: an account outside group `systemd-journal` gets exit 1 from `journalctl --system` ("No journal files were opened due to insufficient permissions"), and `journalctl -g` also exits 1 when nothing matches, so with `-g` the two cases look the same. Filter in your own code and treat a non-zero exit as "not readable".

Check: `sh modules/monitoring/disk-monitor/tests/test_disk_monitor.sh` (flat+step, steady 5 GB/h, drop, shrink; fake journal with ENOSPC lines, denied system journal), and the mutants in the PR for #1096.

**Lesson:** for any threshold monitor on a sampled value, also watch the error events the value causes, and separate steps from trends before computing a rate.
