# Lesson: update a "since" stamp on every run, before any early return (#1409)
Topics: workers testing

LOW-BUSY kept its "queued since" stamp inside the code that only runs at the end of a full alarm pass, so a run that returned early (router off, STOP-ALL, stale heartbeat, limits) or a gap between two `show` calls left an old stamp and the alarm could fire for cards that were not queued all window. Rule: a stamp that means "true the whole time" is updated by one small step at the top of every run, and "unknown" counts as "not true" (clear it). Test the gap with a run in the other mode and one early-return path, then mutate the clear away (tools/run-mutation: 4 tests failed).
