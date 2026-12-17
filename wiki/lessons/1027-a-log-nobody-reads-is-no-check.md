# Lesson: a plan line "X is logged for Y" needs a check that Y reads it (#1027)

The daily-reflection plan (section 3) said the cost of each run "is appended to a log the usage report reads". The run did write costs.log, but nothing read it: `grep costs.log modules/claude/usage` found nothing. Step 5 (cost check, due 2026-12-15) then had no report to look at, and it ran 2 days late. A worker could not open the log either: it lives in the manager's home (permission denied).

Fix: when a plan says data is written for a reader, build the reader (or a test that it reads the file) in the same step as the writer. Also tell workers where a check's data lives: data in another account's home has to be read by that account.

Check: `tools/report-reflection-cost` prints the step-5 numbers; `bash tests/test_report_reflection_cost.sh` passes.
