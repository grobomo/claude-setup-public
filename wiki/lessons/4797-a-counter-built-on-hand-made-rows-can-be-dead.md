# Lesson: a counter tested only on hand-made rows can be dead in production (#4797)
Topics: workers testing

The #4447 counter of user keys with no card printed 0 for days: the feed rows that collect-planner-feeds builds had "t": null, the scorecard read a file that does not exist, and the age limit was 12 h. Its test wrote its own rows with a "t" and set the feed path by env, so it never ran the real producer or the real path lookup. Rule: test an alarm end to end through the producer of its input and the default lookup, and make "no data" show up as a problem, not as a quiet line. Also: a lane that hands work to workers needs a path that does not depend on spare capacity; a path that only fires when workers are idle is closed exactly when the queue is long (RCA 0194).
Check: tests/runner/test_collect_planner_feeds.py (t on delegate rows), tests/runner/test_planner_user_lane.py.
