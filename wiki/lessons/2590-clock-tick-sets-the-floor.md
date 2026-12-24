# Lesson: a job folded into the clock keeps its old cadence only on a lane whose tick is at most that period (#2590)
Topics: deploy-and-services testing

task-line-writer ran every 5 min on its own timer. The first fold put it in user-jobs.d, whose tick is one cleanups run (15 min), so it slowed to 15 min. After the 1-min fast lane landed (user-jobs-fast.d, decision 0198, #2596) it moved there with `every: 5`, back to 5 min. Check the lane's tick before you copy a cadence, keep the timeout inside the lane's budget (`tests/clock/test_user_jobs_budget.py`), and fix every place that quotes the cadence (README cost, the script's docstring, the job's test).
