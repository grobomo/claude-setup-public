# Lesson: folding a job means removing every other place that runs it (#2545)
Topics: deploy-and-services testing

clean-own-tmp already ran as a cleanups job; adding the clock job without deleting that line would run it twice. Before a fold, grep the job name in every runner list, not only for its timer, and test that the old entry is gone.

Check: `bash tests/test_clock_job_clean_own_tmp.sh`.
