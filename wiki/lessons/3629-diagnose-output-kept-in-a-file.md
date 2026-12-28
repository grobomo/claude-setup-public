# Lesson: a job that runs a long claude -p run keeps its stdout in a file and counts the run before it starts (#3629)
Topics: testing deploy-and-services

diagnose.run_claude sent stdout to DEVNULL, so an escalation could not point at what claude said. The pain-diagnose clock job now passes out_dir: stdout goes to CASE.out and the escalation text names the path. The daily run count (4 a UTC day on the hub clock) is written before the run, so a crash still uses the slot and a loop cannot burn the budget.

Check: bash tests/test_clock_job_pain_diagnose.sh; a mutation that picks the newest case (max instead of min) fails it.
