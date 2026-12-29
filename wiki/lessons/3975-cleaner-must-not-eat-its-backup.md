# Lesson: a cleaner that trusts git as the backup must never walk into .git (#3975)
Topics: testing shell-and-scripts

The janitor deletes a purgatory file only when git holds it. Its fixture root was a git repo, and a run with a faked clock 61 days ahead moved the old `.git` objects to the purgatory too; the next run's `git log` then failed and the backed-up file was skipped as "no backup". On a real host the same bug would destroy the repo that is the backup.

A second trap in the same test: hashing a file to log its sha256 bumps its atime (relatime updates when atime <= mtime), so a dry run made every old file "new". Open for reading with O_NOATIME when age counts atime.

Check: `bash modules/monitoring/janitor/tests/test_janitor.sh` has ".git never moved" and "dry run did not reset ages (O_NOATIME)".
