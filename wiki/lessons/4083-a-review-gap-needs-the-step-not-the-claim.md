# Lesson: when a fix needs root data, queue the read-only root step and say the card stays open (#4083)
Topics: security deploy-and-services

- Point: a worker cannot read sudo.log, so naming the caller cannot be done by guessing. Pin the read-only script in a wiki/queue steps file and record the options in a decision.
- Gotcha: a review "failure" may not reproduce. Re-run the suites on current main before changing code; here all passed.
