# Lesson: a split that files cards must mark its Plan comment too (#3335)
Topics: workers testing

The split memory was written only when a split found nothing, so a split that filed cards left no mark: the next tick split the same Plan again and the p0 item said "found nothing" falsely. Mark the Plan on every outcome that used it, except a full allowance (more cards may still be needed).

Check: tests/test_route_split_backoff.sh M1-M3.
