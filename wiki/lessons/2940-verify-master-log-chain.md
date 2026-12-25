# Lesson: a check nobody schedules finds nothing (#2940)
Topics: testing shell-and-scripts

master-log verify (#2907) existed, but no timer ran it, so a broken hash chain would have gone unseen. The daily clock job runs it and writes one guard.chain_broken line (level 3) only on failure. The job always exits 0: the alarm goes through the master log, not a failed unit. The test proves both cases, and a mutation (always write) fails the clean case.

Check: bash tests/test_clock_job_verify_master_log_chain.sh
