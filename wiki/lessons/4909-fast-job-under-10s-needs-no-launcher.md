# Lesson: a job that takes under 10 s goes inline in the fast lane, no launcher (#4909)
Topics: deploy-and-services testing
Time the job first (0.4 s here). Fast-lane manifest {"every": 15, "timeout": 10}: the slow lane stays untouched and the budget test passes.
