# Lesson: when a splitter hits its floor, the next step must shrink the unit (#4263)
Topics: workers
#4250 split a post in halves until each part passed the claim gate. A part of one item cannot be split again, so it was dropped, and the tick posted nothing. Halving has a floor; at the floor, trim the unit (cut unquoted sentences) and tell the producer the budget up front.

Check: tests/test_planner_partial_post.sh case (d) and (e).
