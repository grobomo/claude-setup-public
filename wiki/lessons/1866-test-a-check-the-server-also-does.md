# Lesson: a client-side check the server also makes needs its own unit test (#1866)
Topics: testing

The merger asks the hub for verdicts of one sha, and the hub already filters by sha. A mutation that dropped the merger's own sha check passed every integration case, so the check looked dead. Defense in depth is only real if a test feeds the client rows the server would never send (here a direct call with another sha's row). Also: a shared in-memory fake keeps state between cases; reset it in the shared `reset()` or an earlier verdict leaks into a later case.
