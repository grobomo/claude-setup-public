# Lesson: log the cause while it is happening (#896)

Swap filled and the app slowed, but nothing recorded which process did it, so the cause was a guess. A cheap read-only sampler (tools/log-memory-hogs, every 2 min) now writes one jsonl row when swap or RAM runs low: top 8 processes by RSS+swap and memory per user slice. Rate limit (5 min) and a 1 MB rotate keep it from becoming the problem. The session facts show the newest row.

Pattern: for a rare incident, add a threshold-triggered recorder before the next one, with env overrides for paths so tests can use fake /proc files.

Check: `python3 -I tools/log-memory-hogs --fact` prints the line after a low-memory row.
