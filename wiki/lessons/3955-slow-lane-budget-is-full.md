# Lesson: the slow clock lane is exactly full, so a new job there must pay for its timeout (#3955)
Topics: deploy-and-services testing
A job moved into modules/clock/user-jobs.d adds timeout/4 to the budget in tests/clock/test_user_jobs_budget.py, and the lane sat at 1500 s of 1500 s. Run that test before moving a job between lanes; free the seconds by trimming a cap that has headroom, not by raising the runner timeout.
