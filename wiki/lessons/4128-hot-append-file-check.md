# Lesson: a rule that lives only in a lesson is never applied; add a daily check that finds the breach (#4128)
Topics: clock pain

Lesson 489 (one file per entry) was found by hand for the pain-row tables after 7 rebase runs (RCA 0056). A file that many merged PRs only append to is a conflict magnet. check-hot-append-files counts, per file, merged commits in 48 h; 8 or more, all append-only, gives one pain alarm per file, once.

Check: tests/test_clock_job_check_hot_append_files.sh (append-only file alarms, mixed file does not, no repeat, split file skipped).
