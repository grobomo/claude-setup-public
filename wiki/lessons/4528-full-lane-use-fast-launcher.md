# Lesson: when the slow lane is full, ship the job as a 10 s launcher in the fast lane (#4528)
Topics: deploy-and-services testing
PR 3990 kept the job in the slow lane and trimmed its timeout; five fix runs later it still failed test_real_dir_fits. The fast lane has room for a 10 s launcher (every: 60) and its cap test names the limit. Run tests/clock/test_user_jobs_budget.py before choosing a lane.
