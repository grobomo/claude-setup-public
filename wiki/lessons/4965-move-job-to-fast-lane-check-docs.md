# Lesson: moving a clock job between lanes also moves its test path, org-chart line and every value (#4965)
Topics: deploy-and-services testing
A 10 s launcher moved from user-jobs.d (every 4 = 60 min) to user-jobs-fast.d needs every 60 (one tick is 1 min there). Grep the old path in tests/ and wiki/ and update the org-chart Starts line (#4528).
