# Lesson: key a recurring task by its slot, not by the day, and validate every entry before the first post (#3307)
Topics: workers
<!-- Index: Lesson: key recurring tasks by slot (#3307) -->

- A day key (report-NAME-DAY) makes an hourly or twice-daily report fire once a day. Key by the slot start (epoch seconds): a replay in the same slot finds the same task, the next slot makes a new one.
- Compute all slots first, post after: a bad config entry then raises with nothing posted, not half the list.
- Test DST with an epoch literal checked by `date -u -d @N`, not one computed by the code under test.
