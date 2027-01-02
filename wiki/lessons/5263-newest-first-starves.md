# Lesson: a capped queue served newest first starves the oldest item (#5263)
Topics: workers testing

**Lesson:** when arrivals match the per-run cap, newest first never reaches old items. Serve FIFO, and test it over several runs with a standing backlog, not one run.
