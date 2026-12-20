# Lesson: a fake-gh test must export every variable the fake reads (#1685)
Topics: general

A shell test set `FAKE_PRS=x; check ...` without `export`, so the fake gh saw an empty value, failed, and the tool's catch-all printed `null`: the failure looked like a real "no data" answer. Export what the fake reads, and when a tool turns every error into `null`, debug by running it once without the catch-all. The mutation `merges == 0` to `< 0` is equivalent (division by zero also lands on `null`), so it is not a useful check.
