# Lesson: a WIP save must not run the pre-push tests, and a kill must be named (#1558)
Topics: workers

- A stop-time save has a hard time limit; the pre-push hook waits on the machine-wide test lock, so the limit hit with a bare rc=1. Push WIP with --no-verify (no PR; the real push runs the tests).
- **Lesson:** name a timeout by elapsed time too, not only rc 124/137: wrappers turn a kill into their own rc.
