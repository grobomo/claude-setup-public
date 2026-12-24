# Lesson: when folding a timer into a shared runner, check its old period against the runner's tick, or the job silently slows down (#2596)
Topics: deploy-and-services

deadline-tick (3 min) and secretary (2 min) moved into a 15-min clock lane with `every: 1` and ran 5-7x less often; no test failed because each test checked only `every: 1`. Fix: a lane per tick size, and a test that pins `every` to the old period in that lane's minutes. Decision 0198.
