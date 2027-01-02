# Lesson: a check may call a failure recovered only on a newer passing run (#4949)
Topics: testing workers

A check that reads a sliding window turns "the failure left the window" into "ok". Keep the failure in a small state file and clear it only on evidence: a newer passing run of the same job. **Lesson:** absence of failure is not success.
