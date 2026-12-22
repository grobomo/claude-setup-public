# Lesson: a stamp written before a failed run hides a slow job for a whole period (#2001)
Topics: shell-and-scripts testing
<!-- Index: Stamp before a failed run hides slow jobs (#2001) || back-date the stamp on failure -->

Stamping before the run stops a broken job from retrying every minute. But when the job then fails, a daily job stays hidden for 24 h and a weekly one for 7 days (seen when every job failed on a bad timeout syntax). Fix: on failure, back-date the stamp so the job is due after min(period, RETRY), RETRY 3600. Test with the stamp arithmetic (99 s before, 101 s after), not with sleeps.

**Lesson:** a retry rule needs a cap on both sides: not every tick, not a full period.
