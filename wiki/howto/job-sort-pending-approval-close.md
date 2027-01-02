# Job: sort-pending-approval-close
<!-- Index: Job sort-pending-approval-close || hourly: sort Pending approval cards and close superseded ones (#4837) -->

- Does: runs `tools/sort-pending-approval` in closing mode; a superseded card (bucket 3) is dropped through `board drop`, naming the newer card. Bucket 1 cards are logged as "bucket 1" lines (RCA 0204).
- When: hourly (every 4th clock tick, timeout 60 s); flock -n prevents overlap.
- Reads/writes: reads the board and wiki/queue/superseded.txt; writes STATE_DIR/pending-approval-sort.json.
- Log: the job's output in the clock log.
- Turn off: delete modules/clock/user-jobs-fast.d/sort-pending-approval-close.json.
