# Lesson: master-log collapses repeats, so test a once-only guard with a stub (#3059)
Topics: testing
A once-per-card test that reads the real master log passes even without the guard, because master-log merges identical kind+subject lines within 10 minutes. Count calls to a stub MASTER_LOG_CMD instead, then mutate the guard and see the test fail.
