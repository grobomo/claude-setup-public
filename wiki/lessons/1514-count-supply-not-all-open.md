# Lesson: a "room" check must count only work that can still run (#1514)
Topics: workers testing

The auto-split (#556) counted every OPEN p0-of-N card as supply. Cards in Verify or waiting on an open PR cannot be worked, so with 28 of them `room = workers - open_` went negative and the split never ran while workers idled. Count only what a worker can start: Now, or Queued, for workers, not blocked, no route row, not a parent.

Check: tests/test_route_split_count.sh (28 Verify cards -> split; 5 startable -> none). Restoring the old count fails it.
