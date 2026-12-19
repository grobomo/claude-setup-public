# Lesson: measure busy time from start/end events, not from snapshots (#1399)
Topics: workers testing

Router snapshots undercount (fix and wake runs are not "running" routes: claude2 read 34% there, 76% from its run log). Log one line per start and per end on the worker, then merge overlapping intervals and count an unmatched start as open until the window end. A host that cannot be read must print "unreadable", never 0%: a zero looks like an idle worker.

Check: `sh tests/test_measure_worker_busy.sh`.

- Count only real runs (route-N, fix, wake, CI-fix) from a step log: housekeeping calls (du, rules-sync) share the file. A start with no end belongs to a crash: close it at the next start, not at "now" (#1399). Per-worker tick rows go in their own file: another script trims router-history.jsonl by line count.
