# Lesson: when a job lands somewhere other than the card said, write the reason on the job page and test for it, not only in the PR body (#4387)
Topics: clock testing

A PR body is gone from view after the merge. PR 3939 moved journal-flag-waits to the 1-min lane, but only its body said so, and the review asked again. The reason now lives on wiki/howto/job-journal-flag-waits.md, and tests/test_clock_job_journal_flag_waits.sh fails if the line is dropped.
