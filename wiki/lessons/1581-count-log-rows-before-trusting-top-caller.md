# Lesson: before trusting a "top caller" report, compare the log's row count with the quota that ran out (#1581)
Topics: workers shell-and-scripts

The REST quota (5000 calls/h) ran out, yet the gh call log held only 126 KB for 87 hours: a few hundred rows per hour at most. So the log misses most callers (only processes started under the gh shim's PATH are logged), and a top-caller report from it can name the wrong culprit. Check: rows per hour in calls.tsv versus the calls the quota says were made (`gh api rate_limit` used = limit - remaining). If they differ by much, fix the coverage first, then cut the top caller.
