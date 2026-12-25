# Lesson: a timer due time that falls inside a still-running run is not a missed run, because systemd does not start a unit that is still active (#2877)
Topics: deploy-and-services testing

- Context: list-scheduled-jobs counted "cleanups missed 5 due run(s)": the job runs about 2 min and its timer fires during the run.
- Rule: to judge a gap, know when each run ended, not only when it started. A due time covered by [start, end] is fine.
- Gotcha: a run with no end record (end lost past the journal cut) must not cover later due times, or one lost record hides every later miss. Only the newest run may be "still running".
- Check: tests/test_list_scheduled_jobs.sh "long run:" checks.
