# Lesson: a job that takes under 10 s goes inline in the fast lane, no launcher (#4909)
Topics: deploy-and-services testing
RCA (card step 1): PR 4321 added a 60 s job to user-jobs.d and failed only test_real_dir_fits. The slow lane is already over (4 jobs, sum 2400 s, /4 + max = 1200 s, limit 900 s), so any addition fails. Why: the author chose the lane by habit; the budget test runs only at push; fix runs trimmed timeouts, which lesson 4528 says never works. Fourth repeat (PR 4304, #4837, #3955). Wider fix: card #4876.
Fix: time the job first (0.4 s here). A job under 10 s goes inline in the fast lane as {"every": 15, "timeout": 10}, no launcher. The slow lane stays untouched and the budget test passes.
