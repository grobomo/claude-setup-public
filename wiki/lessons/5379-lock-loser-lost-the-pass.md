# Lesson: a caller that exits on a held lock loses its whole pass, so give the important one a bounded wait (#5379)
Topics: workers testing

The wake tick used a non-blocking flock and exited when a 145 s route-now pass held it, so under load whole ticks were lost and only a "return 0" line showed it. Fix: the holder writes its name into the lock file, the wake tick waits up to 170 s, and N losses in a row raise one alert naming the holder. Also: an alarm that only reads a file the failing step writes (the heartbeat) is blind exactly when it is needed; count the losses where they happen.
Check: ROUTE_TEST_ONLY=blocker bash tests/test_route_cards_to_workers.sh
