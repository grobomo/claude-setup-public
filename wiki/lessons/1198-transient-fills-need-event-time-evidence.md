# Lesson: a disk that fills and frees again needs evidence taken while it is full (#1198)

A 15-min sample (and a journal ENOSPC line) says the disk was full, not what filled it: by the next run the files were gone. Add a cheap frequent trigger (1-min `df`) that does the costly look (`du`, open files) only over a threshold, rate-limited, and keep the last few files. Link the newest one from the alert.

Check: `sh modules/monitoring/disk-monitor/tests/test_snapshot_disk_fill.sh`.
