# Lesson: a "waiting" sensor cannot see low yield; judge the share of good results too (#4121)
Topics: pain
<!-- Index: Planner yield sensor lesson (#4121) -->

Planner_starved only judged idle workers, so 42 posted of 74 ticks (with 31 failed) raised nothing. Add a window of the newest N results and a ratio test; keep "fewer than N rows" as no judgement so a fresh state is not an alarm.
