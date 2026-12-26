# Lesson: log a run's duration on its end line instead of pairing start and end lines later (#3277)
Topics: clock monitoring

A report that pairs job.started with job.done guesses: master-log drops level-0 lines, a lost or rotated start line makes a 10-minute "run" out of two unrelated events, and parallel runs of one name cross. The job runner knows the real time (time.monotonic() around the run), so it writes "ok in N.N s" and the report just parses it. Timeouts already carried their bound ("timed out after Xs"). Rule: measure where the event happens, and make the log line self-contained; readers then need no state. Test it with two lines far apart in ts but a short logged time.
