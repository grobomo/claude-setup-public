# Lesson: keep a content hash per reviewed file so a weekly model review never repeats itself (#4025)
Topics: clock

A weekly model job over a growing folder costs tokens each run. Record sha256 of each file after its cards are filed (not before): an unchanged file is skipped, an edited one is re-reviewed, a crash retries only that file. Prove it with a mutation that drops the skip line.

Sources: #4025 (card), #1728 (RCA review idea), decision 0280, tests/test_clock_job_weekly-rca-review.sh. Mutation (#4029): tools/run-mutation drops the `grep -qxF "$h" "$state"` skip line from tools/run-rca-review; the test prints CAUGHT with FAIL: dedup failed.
